require 'shellwords'

# Cookbook:: rb-backup-transfer
# Provider:: config
#
# Installs vsftpd/tftp-server as config-backup transfer targets for
# redborder-webui's BackupPolicy (transfer_method: 'ftp'/'tftp'): a network
# device pushes its running/startup config here, and redborder-webui reads
# it back as an FTP/TFTP client.

action :add_ftp do
  ftp_user = new_resource.ftp_user
  ftp_password = new_resource.ftp_password
  ftp_upload_dir = new_resource.ftp_upload_dir

  dnf_package 'vsftpd' do
    action :install
  end

  execute 'create_ftp_backup_user' do
    command "/usr/sbin/useradd -r -s /sbin/nologin #{Shellwords.escape(ftp_user)}"
    ignore_failure true
    not_if "getent passwd #{Shellwords.escape(ftp_user)}"
  end

  # ftp_password comes from the "passwords"/"ftp" data bag: build the
  # chpasswd input with Shellwords rather than embedding it inside a
  # quoted shell string, since a password containing a "'" would otherwise
  # break out of the quoting.
  execute 'set_ftp_backup_user_password' do
    command "echo #{Shellwords.escape("#{ftp_user}:#{ftp_password}")} | chpasswd"
    sensitive true
    not_if { ftp_password.nil? || ftp_password.empty? }
  end

  # vsftpd refuses to chroot a user into a directory that user can write
  # to, so the chroot root stays root-owned and uploads land in a writable
  # subdirectory underneath it.
  directory ftp_upload_dir do
    owner 'root'
    group 'root'
    mode '0755'
    recursive true
  end

  directory "#{ftp_upload_dir}/incoming" do
    owner ftp_user
    group ftp_user
    mode '0770'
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

  Chef::Log.info('FTP backup-transfer server has been configured')
end

action :remove_ftp do
  ftp_user = new_resource.ftp_user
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

  execute 'delete_ftp_backup_user' do
    command "/usr/sbin/userdel #{Shellwords.escape(ftp_user)}"
    ignore_failure true
    only_if "getent passwd #{Shellwords.escape(ftp_user)}"
  end

  Chef::Log.info('FTP backup-transfer server has been stopped and cleaned up')
end

action :add_tftp do
  tftp_directory = new_resource.tftp_directory

  dnf_package 'tftp-server' do
    action :install
  end

  directory tftp_directory do
    owner 'nobody'
    group 'nobody'
    mode '0770'
    recursive true
  end

  directory '/etc/systemd/system/tftp@.service.d' do
    recursive true
  end

  # RHEL/Rocky's tftp-server ships in.tftpd without -c (create/allow
  # upload), so a plain "get" works out of the box but a device's "copy
  # running-config tftp://..." (a write request) is refused until this
  # drop-in adds it.
  template '/etc/systemd/system/tftp@.service.d/override.conf' do
    source 'tftp-service-override.conf.erb'
    cookbook 'rb-backup-transfer'
    variables(directory: tftp_directory)
    notifies :run, 'execute[reload systemd for tftp]', :immediately
  end

  execute 'reload systemd for tftp' do
    command 'systemctl daemon-reload'
    action :nothing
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

  directory '/etc/systemd/system/tftp@.service.d' do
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
