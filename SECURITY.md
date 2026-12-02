# Security Policy

## Supported Versions

Use this section to tell people about which versions of your project are
currently being supported with security updates.

| Version | Supported          |
| ------- | ------------------ |
| 5.1.x   | :white_check_mark: |
| 5.0.x   | :x:                |
| 4.0.x   | :white_check_mark: |
| < 4.0   | :x:                |

## Reporting a Vulnerability

Use this section to tell people how to report a vulnerability.

Tell them where to go, how often they can expect to get an update on a
reported vulnerability, what to expect if the vulnerability is accepted or
declined, etc.

## Accepted Dependency Advisories

| Advisory | Package | Status |
| -------- | ------- | ------ |
| glib `VariantStrIter` unsoundness (RUSTSEC-2024-0429), fixed in 0.20.0 | `glib` 0.18.5 (Rust, Tauri desktop app) | No fix available. Only reachable through Tauri's GTK3 stack (`gtk`, `webkit2gtk`, `wry`, `tao`), which is pinned to glib 0.18 and is compiled for Linux targets only. Revisit when Tauri moves to newer GTK bindings (`cargo tree -i glib --target x86_64-unknown-linux-gnu`). |
