# XWiki Helm Chart

This is the XWiki [Helm Chart](https://helm.sh/) aiming to ease the deployment in both Local and Highly Available setups.  

## Usage

Please check the [documentation](https://extensions.xwiki.org/xwiki/bin/view/Extension/XWikiHelm/) about this chart. 

## Releases

A push on `master` releases a new version, and a push on `next` a pre-release (`X.Y.Z-Beta.N`), when its commits
need one. The version and the release notes come from the [JIRA issues](https://jira.xwiki.org/browse/HELM) of the
commits, named `HELM-NNN: <JIRA issue title>`:

* a New Feature gives a new minor version, any other issue a patch version;
* a `BREAKING CHANGE: <description>` footer in a commit, or the `breaking` label on its issue, gives a new major version;
* `[Misc]` commits do not trigger a release.

Helm ignores the pre-releases unless asked: use `helm install --devel`, or `--version X.Y.Z-Beta.N`, to test one.

Before upgrading an existing release to 2.0.0 or one of its betas, read [Upgrading to 2.0.0](UPGRADE-2.0.0.md).

## Resources

* XWiki Installation Guide: https://www.xwiki.org/xwiki/bin/view/Documentation/AdminGuide/Installation
* XWiki Docker : https://github.com/xwiki-contrib/docker-xwiki

## Project Information

* Project Lead: [Guilherme Sautner](https://www.xwiki.org/xwiki/bin/view/XWiki/sautner)
* [Documentation](https://extensions.xwiki.org/xwiki/bin/view/Extension/XWikiHelm/)
* [Issue Tracker](http://jira.xwiki.org/browse/HELM)
* Communication: [Forums & Mailing Lists](https://dev.xwiki.org/xwiki/bin/view/Community/Discuss), [Chat](https://dev.xwiki.org/xwiki/bin/view/Community/Chat)
* [Development Practices](http://dev.xwiki.org)
* Minimal XWiki version supported: XWiki 8.4
* License: LGPL 2.1
* Translations: N/A
* Sonar Dashboard: N/A
* Continuous Integration Status: N/A
