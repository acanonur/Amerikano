# Third-party notices

Bir El Daha is built with the open-source packages below (declared in `project.yml`). Each one is used under its own licence;
the licence texts are in the linked repositories. The exact versions that ship are recorded in the `Package.resolved` file that
Xcode writes when it resolves the packages.

| Package | Used for | Licence |
| --- | --- | --- |
| [Firebase iOS SDK](https://github.com/firebase/firebase-ios-sdk): `FirebaseAuth`, `FirebaseFirestore`, `FirebaseCore` | Sign-in and online rooms (only when the build contains a Firebase configuration) | Apache-2.0 |
| [GoogleSignIn-iOS](https://github.com/google/GoogleSignIn-iOS) | "Continue with Google" | Apache-2.0 |

These packages bring their own dependencies, among them [gRPC](https://github.com/grpc/grpc) and
[abseil](https://github.com/abseil/abseil-cpp) (Apache-2.0, gRPC also bundles BoringSSL),
[LevelDB](https://github.com/google/leveldb) (BSD-3-Clause), [nanopb](https://github.com/nanopb/nanopb) (zlib),
[GoogleUtilities](https://github.com/google/GoogleUtilities), [GTMSessionFetcher](https://github.com/google/gtm-session-fetcher),
[GTMAppAuth](https://github.com/google/GTMAppAuth) and [AppAuth-iOS](https://github.com/openid/AppAuth-iOS) (Apache-2.0).
See each repository for the exact terms.

The card game engine (`Packages/AmerikanoCore`), the user interface, the logo and the app icon are original work of the
project owner. The app uses Apple's system fonts and SF Symbols under Apple's licence terms.
