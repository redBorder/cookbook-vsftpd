# Cookbook:: rb-backup-transfer
# Recipe:: default
#
# In redborder, this resource is invoked directly by rb-manager::configure
# with real properties; this stub call just exercises it if this cookbook
# is ever added to a run_list on its own.
rb_backup_transfer_config 'config' do
  action :add_ftp
end
