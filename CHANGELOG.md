cookbook-vsftpd CHANGELOG
===============

## 1.0.4

  - Miguel Negrón
    - [5b0cf96] Merge pull request #8 from redBorder/improvement/#28026_cookbook_sbom_deps
  - manegron
    - [d5097bd] Add the cookbook dependencies and the installed packages to the SBOM

## 1.0.3

  - Miguel Negrón
    - [0762b5a] Merge pull request #7 from redBorder/improvement/#28023_actions_node24
  - manegron
    - [e88a741] Update the pinned actions to their Node 24 versions

## 1.0.2

  - Miguel Negrón
    - [8a5edb0] Merge pull request #3 from redBorder/improvement/#27985_pin_ci_tools
  - manegron
    - [d281d3f] Pin the CI tools and restrict the workflow token

## 1.0.1

  - Miguel Negrón
    - [cf6b12e] Merge pull request #2 from redBorder/feature/sbom
  - manegron
    - [cf6b12e] Generate the SBOM and the vulnerability report of each release

## 1.0.0

  - Miguel Negrón
    - [3ddcd08] Merge pull request #1 from redBorder/feature/#26715_make_backup_policy_compatible_with_proxies
  - manegron
    - [3ddcd08] Merge pull request #1 from redBorder/feature/#26715_make_backup_policy_compatible_with_proxies
    - [a0c4d85] Add PASSWORD_LENGTH
  - Juan Soto
    - [371f202] Install the ephemeral FTP account script alongside vsftpd
    - [cc41416] Add script to manage ephemeral FTP backup accounts locally on nodes webui can't SSH into

## 0.0.5

  - manegron
    - [943ba29] Adapt cron clean job

## 0.0.4

  - manegron
    - [4b79901] Upload cookbook only if opscode-erchef is active

## 0.0.3

  - manegron
    - [0bb0562] Add sftp

## 0.0.2

  - manegron
    - [042401a] Clean ftp users and only allow ftp group users to ftp
