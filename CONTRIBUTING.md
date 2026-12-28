# Contributing to state_kit

Thank you for taking the time to contribute! Bug fixes, documentation improvements, and new ideas are always welcome. This guide applies to every package in this repository.

## Before you start

- **Questions:** Ask them in the [discussions](https://github.com/RAMb002/state_kit/discussions).
- **Bug fixes and small changes:** You may open a pull request directly, although opening an [issue](https://github.com/RAMb002/state_kit/issues) first is recommended.
- **New features and significant changes:** Please open an issue first, so that the change can be discussed before you start working on it.

## Finding the right package

The kits are built on the smaller packages, so a change in one of those reaches every kit. Make a change in the package that contains the code:

| Area | Package |
| --- | --- |
| Notifiers | `change_notifier_kit` |
| Notifiers provided with provider | `provider_kit` |
| Cubits and Blocs | `cubit_kit` |
| Async states and the tasks that load them | `async_state` |
| Mutations | `mutations` |
| Widgets | `state_widgets` |
| Debounce and throttle | `rate_kit` |
| Test functions and matchers for apps | `state_test` |
| Base types that the packages share | `state_core` |

`change_notifier_kit` and `cubit_kit` have largely the same features. When you change one of them, check whether the other needs the same change.

## Setting up the project

You need Flutter, even for the Dart packages, because all packages share one workspace.

1. Fork the repository, and create a branch from `dev`.
2. In the root folder, install the dependencies of every package:

   ```sh
   flutter pub get
   ```

3. Turn on the Git hook of the project, which keeps [shared README sections](#shared-readme-sections) up to date:

   ```sh
   git config core.hooksPath tool/hooks
   ```

## Making a change

Keep your change focused on one issue or feature, and follow the conventions of the existing code.

### Tests

Every package requires **100% test coverage**, and a pull request below it fails.

- Add tests for new behavior, including the relevant edge cases.
- When you fix a bug, add a test that fails without the fix.
- Change an existing test only when its behavior changes on purpose.

Run the tests in the folder of the package, with `flutter test` for a Flutter package and `dart test` for a Dart package.

### Documentation

When you change the public API, update the documentation comments, the README, and the examples of the package.

### Shared README sections

Some README sections appear in several packages. The original is marked with `<!-- #region name -->`, and every copy with `<!-- #include package:name -->`. Always change the original. The Git hook updates the copies when you commit, and stops a commit that changes a copy.

- A copy can replace a word, as in `<!-- #include package:name notifier=Cubit -->`.
- The root README contains the sections that every package has, such as the ending. A copy of them is marked with `<!-- #include root:name -->`.
- Without the hook, run `dart run tool/sync_readmes.dart` to update the copies.

### Changelog

Add a note for every change to the code of a package, under `## Unreleased` at the top of its `CHANGELOG.md`. Add the heading if it is missing, and start the note of a breaking change with `**Breaking:**`:

```markdown
## Unreleased

- Add `Debounce.flush`.
- **Breaking:** rename `Throttle.stop` to `Throttle.cancel`.
```

Do not change version numbers. A release calculates them from these notes.

A pull request fails when it breaks the public API of a released package without a `**Breaking:**` note. Run `dart tool/breaking_changes.dart` to check it yourself. Changed behavior cannot be detected: if you had to change an existing test, the change is probably breaking.

## Opening a pull request

1. Format and analyze the code in the root folder:

   ```sh
   dart format .
   dart analyze --fatal-infos .
   ```

2. Make sure that all tests pass.
3. Keep your commits atomic, with clear messages. The maintainers may squash them.
4. Open the pull request to `dev`, describe the change, and link the related issue.
5. Wait for the **CI passed** check. It tests every package, and must be green before a review.

Reviewers may request more tests, documentation, or changes before they approve a pull request.

## Releasing

For maintainers:

1. Open a pull request from `dev` to `main`, and merge it with a merge commit.
2. Run the **Release** workflow on `main` with the dry run turned off. It shows every package with its new version and changelog, and runs every check on them.
3. When every check has passed, the workflow waits for you. Click **Review deployments**, select `release`, and choose:
   - **Approve and deploy** pushes the new versions and their tags together, and publishes the packages to pub.dev.
   - **Reject** stops the release. Nothing is changed.
4. Merge the pull request from `main` to `dev` that opens afterwards, with a merge commit.

A dry run stops before step 3. The workflow asks only the required reviewers of the `release` environment, and fails when there are none.

To release a single package, select it when you run the workflow. The notes of the other packages stay unreleased, except for the packages that have to go along:

- Packages that depend on a breaking release.
- Packages with notes that a released package depends on, because its new code may need theirs.

| Notes under `## Unreleased` | Next version |
| --- | --- |
| Any note | `0.1.0` → `0.1.1` |
| A `**Breaking:**` note | `0.1.0` → `0.2.0` |
| None, but a package it depends on has a breaking release | `0.1.0` → `0.2.0` |

From `1.0.0` on, these are `1.1.0` and `2.0.0`. To choose a version yourself, enter it as `rate_kit=1.0.0` when you run the workflow.

A new package needs its first version published by hand, with `flutter pub publish`. Push its tag, such as `rate_kit-v0.1.0`, and allow publishing from `workflow_dispatch` events on its pub.dev admin page.

## License

By contributing to state_kit, you agree that your contributions will be licensed under the project's [BSD 2-Clause License](LICENSE).
