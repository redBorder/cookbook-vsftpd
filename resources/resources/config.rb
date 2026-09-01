# Cookbook:: rb-backup-transfer
# Resource:: config

actions :add_ftp, :remove_ftp, :add_tftp, :remove_tftp
default_action :nothing

# FTP (vsftpd) attributes
attribute :ftp_user, kind_of: String, default: 'rbbackup'
attribute :ftp_password, kind_of: String, default: nil
attribute :ftp_port, kind_of: Integer, default: 21
attribute :ftp_pasv_min_port, kind_of: Integer, default: 21000
attribute :ftp_pasv_max_port, kind_of: Integer, default: 21010
attribute :ftp_upload_dir, kind_of: String, default: '/var/ftp/config-backups'

# TFTP (tftp-server) attributes
attribute :tftp_directory, kind_of: String, default: '/var/lib/tftpboot'
