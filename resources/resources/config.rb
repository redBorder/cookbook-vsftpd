# Cookbook:: vsftpd
# Resource:: config

actions :add_ftp, :remove_ftp
default_action :nothing

# FTP (vsftpd) attributes. Accounts themselves are NOT configured here --
# see providers/config.rb's header comment.
attribute :ftp_group, kind_of: String, default: 'ftpbackup'
attribute :ftp_port, kind_of: Integer, default: 21
attribute :ftp_pasv_min_port, kind_of: Integer, default: 21000
attribute :ftp_pasv_max_port, kind_of: Integer, default: 21010
attribute :ftp_upload_dir, kind_of: String, default: '/var/ftp/config-backups'
