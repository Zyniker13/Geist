# Vendored Unicode IDNA test data

This file is vendored from the Unicode Consortium's IDNA test vectors
(https://www.unicode.org/Public/idna/).

- File: `IdnaTestV2.txt`
- Upstream path: `https://www.unicode.org/Public/idna/latest/IdnaTestV2.txt`
- UTS #46 version: 18.0.0 (file date 2026-02-04)
- License: Unicode, Inc. (see https://www.unicode.org/copyright.html and
  https://www.unicode.org/terms_of_use.html)

The file is the oracle for the library's IDNA (UTS #46) `ToASCII` and
`ToUnicode` operations. Each line is a test case:

```
<id> ; <status> ; <input> ; <output> ; <comment>
```

where `<status>` is `Valid` or `Invalid` and `<output>` is the expected
ASCII form (empty for invalid input). The conformance harness in
`Tests/Conformance/` reads these lines and checks the library against
them.

To update: re-download the file at a new version and record the new
version and date here and in the commit message.
