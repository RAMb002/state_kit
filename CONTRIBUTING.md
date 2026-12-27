# Contributing to ProviderKit

Thank you for taking the time to contribute to ProviderKit! Contributions, bug fixes, documentation improvements, and new ideas are always welcome.

## Proposing a Change

Before starting work on a new feature, significant change, or non-trivial improvement, please **open an issue first** to discuss the proposal.

This helps ensure that the proposed change aligns with ProviderKit's goals before significant development work begins.

For bug fixes and smaller changes, you may submit a pull request directly, although opening an issue first is still recommended.

## Creating a Pull Request

Before creating a pull request, please ensure you have completed the following steps:

1. Fork the repository and create a dedicated branch from `dev`.
2. Keep your changes focused on the proposed issue or feature.
3. Discuss significant changes in the related issue before starting implementation.

### Before Submitting

1. Install all dependencies with `flutter pub get`.
2. If you've fixed a bug or added code that should be tested, add appropriate tests.
3. Pull requests without **100% test coverage** will not be approved.
4. Ensure the complete test suite passes.
5. If you've changed the public API, make sure to update or add the relevant documentation and examples.
6. Update the README when your changes affect user-facing functionality, and add a [changelog note](#changelog) for every change to the code of a package.
7. Format your code with `dart format .`.
8. Analyze your code with `dart analyze --fatal-infos --fatal-warnings .`.
9. Ensure your commits are atomic and have clear, meaningful messages. The maintainers may squash commits upon merge.
10. Create the pull request with a clear description of the changes.
11. Verify that the **CI passed** check is green. It tests every package.

Please make sure all of the above requirements are satisfied before requesting a review. Reviewers may request additional tests, documentation, or changes before a pull request can be approved.

## Documentation

Documentation improvements are welcome.

When changing or adding public APIs, please update the relevant documentation and examples to reflect the changes.

Documentation and examples should remain consistent with the current API.

Some README sections are shared: a package marks them with `<!-- #region name -->`, and the kit READMEs reuse them with `<!-- #include package:name -->`. An include can also replace a word, as in `<!-- #include package:name notifier=Cubit -->`. Sections that every package README has, such as the ending, are written once in the root README and reused with `<!-- #include root:name -->`.

Always change the original section, not a copy. To update the copies automatically with every commit, turn on the Git hook of the project once:

```sh
git config core.hooksPath tool/hooks
```

Without the hook, run `dart run tool/sync_readmes.dart` after changing a shared section. `dart run tool/sync_readmes.dart --check` fails when a copy is out of date.

## Changelog

Add a note under `## Unreleased` at the top of the package's `CHANGELOG.md`. Add the heading if it is missing, and start the note of a breaking change with `**Breaking:**`:

```markdown
## Unreleased

- Add `Debounce.flush`.
- **Breaking:** rename `Throttle.stop` to `Throttle.cancel`.
```

Do not change version numbers. A release calculates them from these notes. A pull request fails when it breaks the public API of a released package without a `**Breaking:**` note. Run `dart tool/breaking_changes.dart` to check it yourself.

Changed behavior cannot be detected. If you had to change an existing test, the change is probably breaking.

## Tests

ProviderKit aims to maintain **100% test coverage**.

When adding or changing functionality:

- Add tests for new behavior.
- Update existing tests when behavior changes.
- Include relevant edge cases.
- Ensure the complete test suite passes before submitting a pull request.

## Code Style

Please follow the existing Dart and Flutter conventions used throughout the project.

Run `dart format` and `dart analyze` before submitting your pull request.

## Releasing

For maintainers:

1. Open a pull request from `dev` to `main`, and merge it with a merge commit.
2. Run the **Release** workflow on `main` with the dry run turned off. It shows every package with its new version and changelog, and runs every check on them.
3. When every check has passed, the workflow waits for you. Click **Review deployments**, select `release`, and choose:
   - **Approve and deploy** pushes the new versions and their tags together, and publishes the packages to pub.dev.
   - **Reject** stops the release. Nothing is changed.
4. Merge the pull request from `main` to `dev` that opens afterwards, with a merge commit.

A dry run stops before step 3. The workflow asks only the required reviewers of the `release` environment, and fails when there are none.

| Notes under `## Unreleased` | Next version |
| --- | --- |
| Any note | `0.1.0` → `0.1.1` |
| A `**Breaking:**` note | `0.1.0` → `0.2.0` |
| None, but a package it depends on has a breaking release | `0.1.0` → `0.2.0` |

From `1.0.0` on, these are `1.1.0` and `2.0.0`. To choose a version yourself, enter it as `rate_kit=1.0.0` when you run the workflow.

A new package needs its first version published by hand, with `flutter pub publish`. Push its tag, such as `rate_kit-v0.1.0`, and allow publishing from `workflow_dispatch` events on its pub.dev admin page.

## License

By contributing to ProviderKit, you agree that your contributions will be licensed under the project's [BSD 2-Clause License](LICENSE).