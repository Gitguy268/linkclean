# Security policy

## Reporting a vulnerability

Please report security problems privately, not in a public issue.

Use GitHub's private reporting form: <https://github.com/Gitguy268/linkclean/security/advisories/new>

Say what you found and how to reproduce it. You should get a reply within a week. Please give the fix time to ship before you publish details.

## Scope

LinkClean reads and rewrites your clipboard, so the most useful reports are about:

- content LinkClean reads or changes that it should leave alone (password manager copies, text that is not a single link);
- a link where it strips something a sign-in, payment or download needs, so the link breaks;
- anything that leaves the Mac (it should make no network requests at all);
- the release build and the GitHub Actions workflows in this repository.

## Supported versions

Only the latest release is supported.
