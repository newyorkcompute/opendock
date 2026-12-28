# Security Policy

## Reporting a vulnerability

Please don't report security problems in public issues, pull requests, or discussions.

Report them privately through GitHub's private vulnerability reporting instead: go to the
repository's [Security tab](https://github.com/newyorkcompute/opendock/security) and click
**Report a vulnerability**, or open
[a new advisory](https://github.com/newyorkcompute/opendock/security/advisories/new)
directly. Only the maintainers can see the report.

Please include:

- What the problem is and what an attacker could do with it
- Steps to reproduce, or a proof of concept
- Your OpenDock version (or commit) and macOS version

We'll acknowledge your report as soon as we can, keep you updated while we work on a fix, and
credit you in the advisory unless you'd rather stay anonymous.

## Supported versions

OpenDock is in early development. Security fixes go into `main` and the latest release only.

## Scope

OpenDock isn't sandboxed. It launches apps and opens files, reads your calendars and reminders when you
grant access, imports layout files in JSON, runs widgets written in JavaScript, and updates itself.
Problems in any of these areas are in scope, for example:

- A crafted layout file or calendar invitation that runs code or opens something you didn't ask for
- A widget that contacts a host it didn't declare, reads another widget's data, or hides what it
  asks for when you install it
- A way to make OpenDock accept an update we didn't publish

A widget can send what you type into its settings to the hosts it declares. That's by design, so
only install widgets from people you trust.
