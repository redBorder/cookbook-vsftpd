# cookbook-vsftpd

[![Build Status][build-shield]][build-url]
[![Linters][linters-shield]][linters-url]
[![License][license-shield]][license-url]

<!-- Badges -->
[build-shield]: https://github.com/redBorder/cookbook-vsftpd/actions/workflows/rpm.yml/badge.svg?branch=master
[build-url]: https://github.com/redBorder/cookbook-vsftpd/actions/workflows/rpm.yml?query=branch%3Amaster
[linters-shield]: https://github.com/redBorder/cookbook-vsftpd/actions/workflows/lint.yml/badge.svg?event=push
[linters-url]: https://github.com/redBorder/cookbook-vsftpd/actions/workflows/lint.yml
[license-shield]: https://img.shields.io/badge/license-AGPLv3-blue.svg
[license-url]: https://github.com/cookbook-vsftpd/blob/HEAD/LICENSE

Chef cookbook to install and configure vsftpd (FTP) as a config-backup transfer target in
redborder environments. redborder-webui's BackupPolicy feature pushes a network device's
running/startup config here, then reads it back as an FTP client.

### Platforms

- Rocky Linux 9

### Chef

- Chef 15.7.0 or later

## Usage

Provides the `vsftpd_config` resource, consumed by `rb-manager::configure`. It sets up
the persistent scaffolding only (package, group, chroot directories, `vsftpd.conf`,
service) -- FTP accounts themselves are not Chef-managed. redborder-webui provisions a
short-lived Linux account directly over SSH for each individual backup/rollback job and
deletes it right after, since a Chef change only takes effect on the next chef-client
convergence, far too slow for a single job. Any such account must be created into
`ftp_group`/`ftp_upload_dir` below to work.

```ruby
vsftpd_config 'Configure FTP backup transfer' do
  action(manager_services['ftp'] ? :add_ftp : :remove_ftp)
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
