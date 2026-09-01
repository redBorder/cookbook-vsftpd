# cookbook-rb-backup-transfer

[![Build Status][build-shield]][build-url]
[![Linters][linters-shield]][linters-url]
[![License][license-shield]][license-url]

<!-- Badges -->
[build-shield]: https://github.com/redBorder/cookbook-rb-backup-transfer/actions/workflows/rpm.yml/badge.svg?branch=master
[build-url]: https://github.com/redBorder/cookbook-rb-backup-transfer/actions/workflows/rpm.yml?query=branch%3Amaster
[linters-shield]: https://github.com/redBorder/cookbook-rb-backup-transfer/actions/workflows/lint.yml/badge.svg?event=push
[linters-url]: https://github.com/redBorder/cookbook-rb-backup-transfer/actions/workflows/lint.yml
[license-shield]: https://img.shields.io/badge/license-AGPLv3-blue.svg
[license-url]: https://github.com/cookbook-rb-backup-transfer/blob/HEAD/LICENSE

Chef cookbook to install and configure vsftpd (FTP) and tftp-server (TFTP) as config-backup
transfer targets in redborder environments. redborder-webui's BackupPolicy feature pushes a
network device's running/startup config to whichever of these is enabled here, then reads it
back as a client.

### Platforms

- Rocky Linux 9

### Chef

- Chef 15.7.0 or later

## Usage

Provides the `rb_backup_transfer_config` resource, consumed by `rb-manager::configure`.
`ftp_accounts` is a `{username => password}` map -- one vsftpd system account is
created per entry, all chrooted into the same upload directory. In redborder,
this comes from every `transfer_ftp` AccountKey in redborder-webui, synced to
the `passwords`/`ftp` data bag's `accounts` field.

```ruby
rb_backup_transfer_config 'Configure FTP backup transfer' do
  ftp_accounts ftp_secrets['accounts'] || {}
  action(manager_services['ftp'] ? :add_ftp : :remove_ftp)
end

rb_backup_transfer_config 'Configure TFTP backup transfer' do
  action(manager_services['tftp'] ? :add_tftp : :remove_tftp)
end
```

## Contributing

1. Fork the repository on Github
2. Create a named feature branch (like `add_component_x`)
3. Write your change
4. Write tests for your change (if applicable)
5. Run the tests, ensuring they all pass
6. Submit a Pull Request using Github

## License

GNU AFFERO GENERAL PUBLIC LICENSE Version 3, 19 November 2007

Authors: Eneo Tecnología S.L. <git@redborder.com>
