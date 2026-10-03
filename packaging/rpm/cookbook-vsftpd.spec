Name: cookbook-vsftpd
Version: %{__version}
Release: %{__release}%{?dist}
BuildArch: noarch

License: AGPL 3.0
URL: https://github.com/redBorder/cookbook-vsftpd
Source0: %{name}-%{version}.tar.gz

Requires: dos2unix

Summary: vsftpd cookbook to install and configure an FTP config-backup transfer server in redborder environments
%description
%{summary}

%prep
%setup -qn %{name}-%{version}

%build

%install
mkdir -p %{buildroot}/var/chef/cookbooks/vsftpd
cp -f -r  resources/* %{buildroot}/var/chef/cookbooks/vsftpd/
chmod -R 0755 %{buildroot}/var/chef/cookbooks/vsftpd
install -D -m 0644 README.md %{buildroot}/var/chef/cookbooks/vsftpd/README.md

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
    if systemctl is-active --quiet opscode-erchef; then
      su - -s /bin/bash -c 'source /etc/profile && rvm gemset use default && env knife cookbook upload vsftpd'
    fi
  ;;
esac

%files
%defattr(0755,root,root)
/var/chef/cookbooks/vsftpd
%defattr(0644,root,root)
/var/chef/cookbooks/vsftpd/README.md

%doc

%changelog
* Wed Aug 26 2026 redBorder - First version
