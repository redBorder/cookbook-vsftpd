require 'json'
require 'shellwords'

# Cookbook:: vsftpd
# Provider:: config
#
# Installs vsftpd as the config-backup transfer target for
# redborder-webui's BackupPolicy (transfer_method: 'ftp'): a network
# device pushes its running/startup config here, and redborder-webui reads
# it back as an FTP client.
#
# Only the persistent scaffolding lives here (package, group, chroot
# directories, vsftpd.conf, service) -- the FTP accounts themselves are
# NOT Chef-managed. redborder-webui provisions a short-lived Linux account
# per backup/rollback job directly over SSH and deletes it right after
# (see Redborder::EphemeralFtpAccount), since a Chef data-bag change only
# takes effect on this manager's next chef-client convergence -- minutes
# away, far too slow for a single job's ~20s window. Any such account
# must still land in ftp_group/ftp_upload_dir below to work.

MANAGED_FTP_ACCOUNTS_FILE = '/etc/vsftpd/rb_backup_accounts.json'.freeze

action :add_ftp do
  ftp_group = new_resource.ftp_group
  ftp_upload_dir = new_resource.ftp_upload_dir

  dnf_package 'vsftpd' do
    action :install
  end

  # vsftpd's default PAM stack (auth required pam_shells.so) rejects any
  # login whose shell isn't listed in /etc/shells, even with the right
  # password. /sbin/nologin still fully blocks interactive/SSH access --
  # it just also needs to be recognized here for PAM's FTP auth to pass.
  execute 'allow nologin shell for FTP-only accounts' do
    command 'echo /sbin/nologin >> /etc/shells'
    not_if 'grep -qx /sbin/nologin /etc/shells'
  end

  group ftp_group do
    action :create
  end

  # One-time migration cleanup: this cookbook used to create/track a
  # persistent system account per passwords/ftp data-bag entry (see git
  # history). That mechanism is gone -- nothing renews or re-tracks these
  # anymore, so anything still listed here is permanently stale.
  if ::File.exist?(MANAGED_FTP_ACCOUNTS_FILE)
    JSON.parse(::File.read(MANAGED_FTP_ACCOUNTS_FILE)).each do |username|
      execute "delete_legacy_ftp_backup_user_#{username}" do
        command "/usr/sbin/userdel #{Shellwords.escape(username)}"
        ignore_failure true
        only_if "getent passwd #{Shellwords.escape(username)}"
      end
    end

    file MANAGED_FTP_ACCOUNTS_FILE do
      action :delete
    end
  end

  # vsftpd refuses to chroot a user into a directory that user can write
  # to, so the chroot root stays root-owned and uploads land in a writable
  # subdirectory underneath it, shared (via ftp_group, setgid) across every
  # account so files stay accessible regardless of which account wrote them.
  directory ftp_upload_dir do
    owner 'root'
    group 'root'
    mode '0755'
    recursive true
  end

  directory "#{ftp_upload_dir}/incoming" do
    owner 'root'
    group ftp_group
    mode '2770'
    recursive true
  end

  # SELinux port labeling and fcontext for this directory (public_content_t
  # -> public_content_rw_t, ftpd_anon_write) are handled by rb_selinux_config
  # (cookbook-rb-selinux), driven by manager_services['ftp'].

  template '/etc/vsftpd/vsftpd.conf' do
    source 'vsftpd.conf.erb'
    owner 'root'
    group 'root'
    mode '0600'
    cookbook 'vsftpd'
    variables(
      port: new_resource.ftp_port,
      pasv_min_port: new_resource.ftp_pasv_min_port,
      pasv_max_port: new_resource.ftp_pasv_max_port,
      chroot_dir: ftp_upload_dir
    )
    notifies :restart, 'service[vsftpd]', :delayed
  end

  service 'vsftpd' do
    service_name 'vsftpd'
    ignore_failure true
    supports status: true, restart: true, reload: true, enable: true
    action [:start, :enable]
  end

  Chef::Log.info('FTP backup-transfer server has been configured ' \
                 '(accounts are provisioned per-job by redborder-webui, not Chef)')
end

action :remove_ftp do
  ftp_group = new_resource.ftp_group
  ftp_upload_dir = new_resource.ftp_upload_dir

  service 'vsftpd' do
    service_name 'vsftpd'
    ignore_failure true
    supports status: true, enable: true
    action [:stop, :disable]
  end

  file '/etc/vsftpd/vsftpd.conf' do
    action :delete
  end

  directory ftp_upload_dir do
    recursive true
    action :delete
  end

  if ::File.exist?(MANAGED_FTP_ACCOUNTS_FILE)
    JSON.parse(::File.read(MANAGED_FTP_ACCOUNTS_FILE)).each do |username|
      execute "delete_ftp_backup_user_#{username}" do
        command "/usr/sbin/userdel #{Shellwords.escape(username)}"
        ignore_failure true
        only_if "getent passwd #{Shellwords.escape(username)}"
      end
    end
  end

  file MANAGED_FTP_ACCOUNTS_FILE do
    action :delete
  end

  group ftp_group do
    action :remove
  end

  Chef::Log.info('FTP backup-transfer server has been stopped and cleaned up')
end
