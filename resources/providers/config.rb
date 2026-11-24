require 'json'
require 'shellwords'
require 'tempfile'

# Cookbook:: vsftpd
# Provider:: config
#
# Installs vsftpd as the config-backup transfer target for
# redborder-webui's BackupPolicy (transfer_method: 'ftp'): a network
# device pushes its running/startup config here, and redborder-webui reads
# it back as an FTP client. The same accounts and chroots are also served
# over SFTP (transfer_method: 'sftp') by the system sshd, via a Match Group
# drop-in.
#
# Only the persistent scaffolding lives here -- FTP accounts are
# provisioned per-job over SSH by redborder-webui's
# Redborder::EphemeralFtpAccount, not Chef (too slow for a single job's
# window). Any such account must be in ftp_group, with its own chroot at
# ftp_upload_dir/incoming/<user> (see below).

MANAGED_FTP_ACCOUNTS_FILE = '/etc/vsftpd/rb_backup_accounts.json'.freeze
PAM_SERVICE_NAME = 'vsftpd-rb-backup'.freeze
CLEANUP_SCRIPT = '/usr/lib/redborder/bin/rb_clean_ephemeral_ftp_accounts.sh'.freeze
# Account management for nodes redborder-webui can't SSH into (client
# proxies), run by redborder-satellite (see rb-hub-satellite's ftp_backup).
ACCOUNT_SCRIPT = '/usr/lib/redborder/bin/rb_ephemeral_ftp_account.sh'.freeze
# Orphaned accounts (job crashed before its own cleanup) older than this
# are removed; a real job only needs its account for ~20s.
CLEANUP_MAX_AGE_SECONDS = 3600
SSHD_SFTP_CONFIG = '/etc/ssh/sshd_config.d/10-rb-backup-sftp.conf'.freeze

action :add_ftp do
  ftp_group = new_resource.ftp_group
  ftp_upload_dir = new_resource.ftp_upload_dir

  dnf_package 'vsftpd' do
    action :install
  end

  group ftp_group do
    action :create
  end

  # Only ftp_group members (redborder-webui's ephemeral accounts) may log in
  # over FTP -- not every local account with a password, as with the
  # package's stock /etc/pam.d/vsftpd.
  template "/etc/pam.d/#{PAM_SERVICE_NAME}" do
    source 'vsftpd-pam.erb'
    owner 'root'
    group 'root'
    mode '0644'
    cookbook 'vsftpd'
    variables(ftp_group: ftp_group)
  end

  # One-time migration cleanup: accounts this cookbook used to create/track
  # from the old passwords/ftp data bag are permanently stale now.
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

  # Each account is chrooted into its own incoming/<user> (root-owned, as
  # vsftpd requires) with a writable incoming/<user>/incoming underneath,
  # both created by redborder-webui -- so one job's account can't see or
  # touch another's files. Kept under incoming/ so cookbook-rb-selinux's
  # public_content_rw_t fcontext covers them. ftp_group only gets traverse
  # here, not listing.
  directory ftp_upload_dir do
    owner 'root'
    group 'root'
    mode '0755'
    recursive true
  end

  directory "#{ftp_upload_dir}/incoming" do
    owner 'root'
    group ftp_group
    mode '0710'
    recursive true
  end

  template CLEANUP_SCRIPT do
    source 'rb_clean_ephemeral_ftp_accounts.sh.erb'
    owner 'root'
    group 'root'
    mode '0750'
    cookbook 'vsftpd'
    variables(
      ftp_group: ftp_group,
      accounts_dir: "#{ftp_upload_dir}/incoming",
      max_age: CLEANUP_MAX_AGE_SECONDS
    )
  end

  template ACCOUNT_SCRIPT do
    source 'rb_ephemeral_ftp_account.sh.erb'
    owner 'root'
    group 'root'
    mode '0750'
    cookbook 'vsftpd'
    variables(
      ftp_group: ftp_group,
      accounts_dir: "#{ftp_upload_dir}/incoming"
    )
  end

  cron_d 'clean_ephemeral_ftp_accounts' do
    action :create
    minute '*/10'
    ignore_failure true
    command CLEANUP_SCRIPT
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
      accounts_dir: "#{ftp_upload_dir}/incoming",
      pam_service_name: PAM_SERVICE_NAME
    )
    notifies :restart, 'service[vsftpd]', :delayed
  end

  service 'vsftpd' do
    service_name 'vsftpd'
    ignore_failure true
    supports status: true, restart: true, reload: true, enable: true
    action [:start, :enable]
  end

  service 'sshd' do
    supports reload: true
    action :nothing
  end

  # Checked with sshd -t before it's put in place: a broken drop-in would
  # otherwise only surface on sshd's next restart, taking admin SSH with it.
  template SSHD_SFTP_CONFIG do
    source 'rb-backup-sftp.conf.erb'
    owner 'root'
    group 'root'
    mode '0600'
    cookbook 'vsftpd'
    variables(
      ftp_group: ftp_group,
      accounts_dir: "#{ftp_upload_dir}/incoming"
    )
    verify do |path|
      Tempfile.create('sshd_config') do |wrapper|
        wrapper.write("Include #{path}\nInclude /etc/ssh/sshd_config\n")
        wrapper.flush
        system('/usr/sbin/sshd', '-t', '-f', wrapper.path)
      end
    end
    notifies :reload, 'service[sshd]', :delayed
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

  cron_d 'clean_ephemeral_ftp_accounts' do
    action :delete
  end

  # Max age 0: every remaining ephemeral account goes, since ftp_group
  # can't be removed below while it's still some account's primary group.
  execute 'delete all ephemeral ftp accounts' do
    command "#{CLEANUP_SCRIPT} 0"
    ignore_failure true
    only_if { ::File.exist?(CLEANUP_SCRIPT) }
  end

  file CLEANUP_SCRIPT do
    action :delete
  end

  file ACCOUNT_SCRIPT do
    action :delete
  end

  file "/etc/pam.d/#{PAM_SERVICE_NAME}" do
    action :delete
  end

  service 'sshd' do
    supports reload: true
    action :nothing
  end

  file SSHD_SFTP_CONFIG do
    action :delete
    notifies :reload, 'service[sshd]', :delayed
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
