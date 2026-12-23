# Third-party notices and release checklist

- [libusb](https://github.com/libusb/libusb) is dynamically linked. See [LGPL 2.1](Licenses/LGPL-2.1.txt). No library binary is committed. The build copies the selected library into the app, changes its install name and applies an ad hoc signature.
- The local development binary was obtained via libusb-package. Its [Apache 2.0 license](Licenses/libusb-package-LICENSE.txt) is retained separately from the libusb license.
- [turing-smart-screen-python](https://github.com/mathoudebine/turing-smart-screen-python) was a reference for the earlier Python implementation. The local reference checkout contains GPL v3. No Python checkout is included here.

Before publication, review code and icon provenance, select a compatible license for the application, and check the exact dependencies used. Before distributing binaries, include the applicable upstream notices and matching source for the bundled libusb build, with build and replacement instructions. Review any additional requirements for the actual distribution method.
