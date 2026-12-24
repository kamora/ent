---
title: Privacy
description: What Ent Engine's site and MCP server keep about you, and what they never see.
---

Ent Engine's site and its MCP server are run by KAMORA Ltd.

## The site

The pages are plain files: they set no cookies and run no analytics or tracking. Like any web server, ours records
each request (the address it came from, the time and the page) in its logs.

## Your MCP key

When you sign in with GitHub on the [account page](/account), we keep:

- your GitHub account's number and username;
- a fingerprint of your key and of your session, never the key itself, so nobody can read your key from our records;
- how many calls your key makes each day, to keep each key within its daily limit.

We do not ask GitHub for your email address or anything beyond your public profile. The MCP server reads only Ent's
documentation: your code never reaches it, and we do not keep what your assistant asks.

The account page sets two cookies: one keeps you signed in for 30 days, the other lasts ten minutes while you sign in
with GitHub. Signing out ends your session at once.
