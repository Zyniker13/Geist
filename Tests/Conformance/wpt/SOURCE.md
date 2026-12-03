# Vendored web-platform-tests (WPT) data

These files are vendored from the web-platform-tests project
(https://github.com/web-platform-tests/wpt), `url/` directory.

- Upstream commit: `d4717eda0cb87a9e36c0e15b11f0f43f266321f3` (branch `master`, committed 2026-12-03)
- License: BSD-3-Clause (see https://github.com/web-platform-tests/wpt/blob/master/LICENSE.md)
- Copyright: Mozilla Foundation and contributors.

Files and their upstream paths:

| Vendored file | Upstream path |
|---|---|
| `urltestdata.json` | `url/resources/urltestdata.json` |
| `setters_tests.json` | `url/resources/setters_tests.json` |
| `toascii.json` | `url/resources/toascii.json` |
| `percent-encoding.json` | `url/resources/percent-encoding.json` |
| `urlencoded-parser.any.js` | `url/urlencoded-parser.any.js` |
| `urlsearchparams-*.any.js` | `url/urlsearchparams-*.any.js` |

The `.any.js` files are the WPT test sources for the
`application/x-www-form-urlencoded` parser and the `URLSearchParams`
operations. They are vendored as the oracle for those behaviors; the
conformance harness in `Tests/Conformance/` extracts the data-driven
cases from them.

To update: re-download the files at a new commit and record the new
commit here and in the commit message.
