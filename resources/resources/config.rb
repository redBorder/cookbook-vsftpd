# Cookbook:: rb-backup-transfer
# Resource:: config

actions :add_ftp, :remove_ftp, :add_tftp, :remove_tftp
default_action :nothing

# FTP (vsftpd) attributes
# ftp_accounts is a {username => password} map -- one system account per
# entry, all chrooted into the same ftp_upload_dir (see providers/config.rb).
attribute :ftp_accounts, kind_of: Hash, default: {}
attribute :ftp_group, kind_of: String, default: 'ftpbackup'
attribute :ftp_port, kind_of: Integer, default: 21
attribute :ftp_pasv_min_port, kind_of: Integer, default: 21000
attribute :ftp_pasv_max_port, kind_of: Integer, default: 21010
attribute :ftp_upload_dir, kind_of: String, default: '/var/ftp/config-backups'

# TFTP (tftp-server) attributes
attribute :tftp_directory, kind_of: String, default: '/var/lib/tftpboot'
