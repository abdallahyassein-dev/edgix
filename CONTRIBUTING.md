# Contributing to Edgix

Thank you for your interest in contributing to **Edgix**! Contributions that keep the core engine fast, pure Dart, zero-dependency, and privacy-first are very welcome.

## Local Setup

1. Ensure you have **Flutter** (`>= 3.19.0`) and **Dart** (`^3.13.7`) installed.
2. Clone the repository and fetch package dependencies:

```bash
git clone https://github.com/abdallahyassein-dev/edgix.git
cd edgix
flutter pub get
```

## Code Quality Checks

Before opening a Pull Request, please run the full verification suite from the repository root:

```bash
# 1. Check formatting
dart format --output=none --set-exit-if-changed .

# 2. Run static analysis (strict casts, inference, and public_member_api_docs)
flutter analyze

# 3. Run SDK unit & widget tests
flutter test

# 4. Run example app tests
cd example
flutter pub get
flutter test
```

## Pull Request Guidelines

- **Keep the core pure Dart:** Do not introduce `package:flutter/...` imports into `lib/src/core/`, `lib/src/math/`, `lib/src/models/`, or `lib/src/storage/`.
- **Keep UI widgets decoupled:** Files in `lib/src/ui/` must import only `package:flutter/widgets.dart` (no `material.dart` or `cupertino.dart`).
- **Zero external runtime dependencies:** Do not add third-party packages to `edgix/pubspec.yaml` without prior discussion in an issue.
- **Zero PII & zero network calls:** Never log raw user identifiers or introduce outbound HTTP requests.
- **Document & test public APIs:** Every public class, method, and field must include concise Dartdoc (`///`) comments and unit/widget tests.

## Maintainer Contact

Maintained by **Abdallah Yassein** — feel free to open an issue or reach out via [GitHub](https://github.com/abdallahyassein-dev), [LinkedIn](https://www.linkedin.com/in/abdallah-yassein/), or email (`abdallahyassein@yahoo.com` / `abdallahyassein351998@gmail.com`).
