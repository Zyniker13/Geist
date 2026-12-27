# Vendored reference: libjpeg-turbo

- **Release:** 3.2.2 (the latest stable release at M0, 2026-12-27)
- **Source:** <https://github.com/libjpeg-turbo/libjpeg-turbo/archive/refs/tags/3.2.2.tar.gz>
- **Licenses:** the IJG License (README.ijg) for the libjpeg API library and
  associated programs, and the Modified (3-clause) BSD License for the
  TurboJPEG API, libspng, and the build/test system; see LICENSE.md in the
  vendored tree. The test images carry their own licenses (see
  testimages/LICENSE.txt: the ICC profiles are from Little CMS under its MIT
  license; the other images are libjpeg-turbo's own test data).

The C sources under `libjpeg-turbo/` are **test tooling only**:
`scripts/build-reference.sh` builds `djpeg`, `cjpeg`, and `jpegtran` from them
into a scratch folder, and the conformance harness decodes the reference test
images with `djpeg -dct int` as the oracle. They are never part of the product.

The test images live in `libjpeg-turbo/testimages/`; the conformance harness
copies them into `Tests/Conformance/testimages/` at M0 setup (a committed copy,
so CI does not need the vendor tree to run the harness — the vendor tree is
what `make-fixtures.sh` and the reference build use).