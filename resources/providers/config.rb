require 'json'
require 'shellwords'

# Cookbook:: rb-backup-transfer
# Provider:: config
#
# Installs vsftpd/tftp-server as config-backup transfer targets for
# redborder-webui's BackupPolicy (transfer_method: 'ftp'/'tftp'): a network
# device pushes its running/startup config here, and redborder-webui reads
# it back as an FTP/TFTP client.

MANAGED_FTP_ACCOUNTS_FILE = '/etc/vsftpd/rb_backup_accounts.json'.freeze

action :add_ftp do
  ftp_accounts = new_resource.ftp_accounts
  ftp_group = new_resource.ftp_group
  ftp_upload_dir = new_resource.ftp_upload_dir

  dnf_package 'vsftpd' do
    action :install
  end

  # Base RHEL/Rocky SELinux policy already labels port 21 as ftp_port_t,
  # but the custom passive range isn't covered by default -- vsftpd would
  # be denied binding to it under enforcing/permissive SELinux otherwise.
  dnf_package 'policycoreutils-python-utils' do
    action :install
    only_if { shell_out('getenforce').stdout.chomp != 'Disabled' }
  end

  execute 'label ftp passive port range for selinux' do
    command "semanage port -a -t ftp_port_t -p tcp #{new_resource.ftp_pasv_min_port}-#{new_resource.ftp_pasv_max_port}"
    only_if { shell_out('getenforce').stdout.chomp != 'Disabled' }
    not_if "semanage port -l | grep -q '#{new_resource.ftp_pasv_min_port}-#{new_resource.ftp_pasv_max_port}'"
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

  # Reconciliation: any account we previously created that's no longer in
  # ftp_accounts (e.g. its AccountKey was deleted in redborder-webui) gets
  # its system user removed, so access is actually revoked rather than just
  # unused client-side.
  previously_managed = ::File.exist?(MANAGED_FTP_ACCOUNTS_FILE) ? JSON.parse(::File.read(MANAGED_FTP_ACCOUNTS_FILE)) : []
  stale_users = previously_managed - ftp_accounts.keys

  stale_users.each do |username|
    execute "delete_ftp_backup_user_#{username}" do
      command "/usr/sbin/userdel #{Shellwords.escape(username)}"
      ignore_failure true
      only_if "getent passwd #{Shellwords.escape(username)}"
    end
  end

  ftp_accounts.each do |username, password|
    execute "create_ftp_backup_user_#{username}" do
      command "/usr/sbin/useradd -r -s /sbin/nologin -g #{Shellwords.escape(ftp_group)} #{Shellwords.escape(username)}"
      ignore_failure true
      not_if "getent passwd #{Shellwords.escape(username)}"
    end

    # password comes from the "passwords"/"ftp" data bag's accounts map:
    # build the chpasswd input with Shellwords rather than embedding it
    # inside a quoted shell string, since a password containing a "'"
    # would otherwise break out of the quoting.
    execute "set_ftp_backup_user_password_#{username}" do
      command "echo #{Shellwords.escape("#{username}:#{password}")} | chpasswd"
      sensitive true
      not_if { password.nil? || password.to_s.empty? }
    end
  end

  file MANAGED_FTP_ACCOUNTS_FILE do
    content ftp_accounts.keys.to_json
    owner 'root'
    group 'root'
    mode '0600'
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

  # Base SELinux policy labels arbitrary directories under /var/ftp as
  # public_content_t (read-only) -- vsftpd refuses to write there even with
  # correct DAC permissions until relabeled public_content_rw_t, and even
  # then local (non-anonymous) users still need ftpd_anon_write on for
  # writes to a public_content_rw_t directory to be allowed.
  execute 'label ftp upload dir for selinux' do
    command "semanage fcontext -a -t public_content_rw_t '#{ftp_upload_dir}/incoming(/.*)?'"
    only_if { shell_out('getenforce').stdout.chomp != 'Disabled' }
    not_if "semanage fcontext -l | grep -q '#{ftp_upload_dir}/incoming(/.*)?'"
  end

  execute 'apply selinux label to ftp upload dir' do
    command "restorecon -R '#{ftp_upload_dir}/incoming'"
    only_if { shell_out('getenforce').stdout.chomp != 'Disabled' }
  end

  execute 'allow local ftp users to write to public_content_rw_t' do
    command 'setsebool -P ftpd_anon_write on'
    only_if { shell_out('getenforce').stdout.chomp != 'Disabled' }
    not_if "getsebool ftpd_anon_write | grep -q ' on$'"
  end

  template '/etc/vsftpd/vsftpd.conf' do
    source 'vsftpd.conf.erb'
    owner 'root'
    group 'root'
    mode '0600'
    cookbook 'rb-backup-transfer'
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

  Chef::Log.info("FTP backup-transfer server has been configured with #{ftp_accounts.size} account(s)")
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

  execute 'unlabel ftp passive port range for selinux' do
    command "semanage port -d -t ftp_port_t -p tcp #{new_resource.ftp_pasv_min_port}-#{new_resource.ftp_pasv_max_port}"
    only_if { shell_out('getenforce').stdout.chomp != 'Disabled' }
    only_if "semanage port -l | grep -q '#{new_resource.ftp_pasv_min_port}-#{new_resource.ftp_pasv_max_port}'"
  end

  Chef::Log.info('FTP backup-transfer server has been stopped and cleaned up')
end

action :add_tftp do
  tftp_directory = new_resource.tftp_directory

  dnf_package 'tftp-server' do
    action :install
  end

  # Leave ownership/mode alone: the tftp-server package creates this
  # directory as root:root, and in.tftpd's "-s" (secure/chroot) startup
  # check refuses to serve out of a directory it doesn't consider safely
  # root-owned, exiting immediately with EX_NOINPUT (confirmed live: it
  # failed to start once this was chowned to nobody:nobody). The daemon
  # itself runs as root (no User= in the systemd unit), so DAC permissions
  # here don't gate its own read/write access anyway.
  directory tftp_directory do
    recursive true
  end

  # NOTE: the live unit triggered by tftp.socket is the plain "tftp.service"
  # (Accept=no in the shipped socket unit), not a templated "tftp@.service"
  # instance -- a drop-in under tftp@.service.d/ silently never applies.
  directory '/etc/systemd/system/tftp.service.d' do
    recursive true
  end

  # RHEL/Rocky's tftp-server ships in.tftpd without -c (create/allow
  # upload), so a plain "get" works out of the box but a device's "copy
  # running-config tftp://..." (a write request) is refused until this
  # drop-in adds it.
  template '/etc/systemd/system/tftp.service.d/override.conf' do
    source 'tftp-service-override.conf.erb'
    cookbook 'rb-backup-transfer'
    variables(directory: tftp_directory)
    notifies :run, 'execute[reload systemd for tftp]', :immediately
    notifies :restart, 'service[tftp.socket]', :immediately
  end

  execute 'reload systemd for tftp' do
    command 'systemctl daemon-reload'
    action :nothing
  end

  # tftp.service is socket-activated on demand; a prior failed start (e.g.
  # from the directory-ownership bug above) leaves it in a "failed" state
  # that systemd won't retry on its own without a reset, so clear that
  # unconditionally before (re)starting the socket.
  execute 'reset failed tftp.service state' do
    command 'systemctl reset-failed tftp.service'
    ignore_failure true
  end

  service 'tftp.socket' do
    service_name 'tftp.socket'
    ignore_failure true
    supports status: true, restart: true, enable: true
    action [:start, :enable]
  end

  Chef::Log.info('TFTP backup-transfer server has been configured')
end

action :remove_tftp do
  tftp_directory = new_resource.tftp_directory

  service 'tftp.socket' do
    service_name 'tftp.socket'
    ignore_failure true
    supports status: true, enable: true
    action [:stop, :disable]
  end

  directory '/etc/systemd/system/tftp.service.d' do
    recursive true
    action :delete
    notifies :run, 'execute[reload systemd for tftp]', :immediately
  end

  execute 'reload systemd for tftp' do
    command 'systemctl daemon-reload'
    action :nothing
  end

  directory tftp_directory do
    recursive true
    action :delete
  end

  Chef::Log.info('TFTP backup-transfer server has been stopped and cleaned up')
end
