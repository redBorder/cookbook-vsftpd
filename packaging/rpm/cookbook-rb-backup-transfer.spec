Name: cookbook-rb-backup-transfer
Version: %{__version}
Release: %{__release}%{?dist}
BuildArch: noarch

License: AGPL 3.0
URL: https://github.com/redBorder/cookbook-rb-backup-transfer
Source0: %{name}-%{version}.tar.gz

Requires: dos2unix

Summary: rb-backup-transfer cookbook to install and configure FTP/TFTP config-backup transfer servers in redborder environments
%description
%{summary}

%prep
%setup -qn %{name}-%{version}

%build

%install
mkdir -p %{buildroot}/var/chef/cookbooks/rb-backup-transfer
cp -f -r  resources/* %{buildroot}/var/chef/cookbooks/rb-backup-transfer/
chmod -R 0755 %{buildroot}/var/chef/cookbooks/rb-backup-transfer
install -D -m 0644 README.md %{buildroot}/var/chef/cookbooks/rb-backup-transfer/README.md

%pre

%post
/usr/lib/redborder/bin/rb_rubywrapper.sh -c
case "$1" in
  1)
    # This is an initial install.
    :
  ;;
  2)
    # This is an upgrade.
    su - -s /bin/bash -c 'source /etc/profile && rvm gemset use default && env knife cookbook upload rb-backup-transfer'
  ;;
esac

%files
%defattr(0755,root,root)
/var/chef/cookbooks/rb-backup-transfer
%defattr(0644,root,root)
/var/chef/cookbooks/rb-backup-transfer/README.md

%doc

%changelog
* Wed Aug 26 2026 redBorder - First version
