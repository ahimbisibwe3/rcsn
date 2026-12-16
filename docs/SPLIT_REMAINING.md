# Remaining splits (hand-off)

State of branch `refactor-split-files` after the Dart, worker and rules stages. Verified with `tool/split_check/check.py`: analyzer output for `lib/` and `test/` is identical to the original commit `7560256`, and the only added code lines are closing braces of new extensions.

## Already split (nothing to do)

- `firestore/*.rules` fragments; `firestore.rules` rebuilds byte-identical.
- `lib/core`: the four long units (router guard, registrar routes, app theme, result PDF) are cut.
- `worker/src`: 16 files split into 66 modules (283 tests pass).
- `lib/providers`: `auth_provider`, `student_provider`, `structure_provider`, `tutor_provider` and `auth_role_resolution` are split. They are now 94–133 lines each, held up only by fields, constructors and `@override` methods, which must stay in the class.
- All of `lib/data/models`, `lib/data/repositories`, `lib/data/services`, `lib/screens/**` and `lib/widgets` had every movable member and every large sibling class moved to part files.

## How to work (rules for any agent)

1. Move or cut only. No behaviour change, no renames of public API, no new dependencies.
2. Use `part` / `part of` (same library) and private or public `extension` blocks in a part file, as the existing splits do. Do not move a public method of a public class if a file that calls it does not import the file that declares it: the extension would not be visible. `check.py` finds these.
3. Cutting a long method means turning blocks of its body into named private functions, methods or private widgets with the same code, called in the same order. Copy the lines unchanged.
4. After each folder run `DART=<path to dart> python3 tool/split_check/check.py`. For pure moves it must end with `RESULT: IDENTICAL`. A cut adds signature lines, so it ends `DIFFERENT`; for a cut, check that the analyzer delta is only new mentions of unresolved Flutter types (`VoidCallback`, `BuildContext`, `IconData`, `Widget`) in the new signatures, one per mention, and nothing else. Then commit with `[skip ci]` to the branch.
5. Dart SDK without Flutter (enough for the check): download `dart-sdk` from conda-forge (`https://conda.anaconda.org/conda-forge/linux-64/`), unpack it, and create a file named `version` containing the version number at the SDK root.

## A. Needs a cut (one unit is longer than ~90 lines, or the file is over 150) — 3 files


**lib/data/models**

- `data/models/pending_action_pending_type.dart` 106 lines: an enum, cannot be split: leave as is (103 lines)

**lib/data/repositories**

- `data/repositories/tutor_repository.dart` 155 lines: over 150: move sibling classes to parts, or cut the longest unit `assignTutorToSubject` (32 lines)


**lib/providers**


**lib/screens/admin**


**lib/screens/bursar**


**lib/screens/director**


**lib/screens/notices**


**lib/screens/principal**


**lib/screens/public**


**lib/screens/registrar**

- `screens/registrar/admissions/admit_applicant_screen.dart` 151 lines: over 150: move sibling classes to parts, or cut the longest unit `build` (75 lines)

**lib/screens/staff**


**lib/screens/student**


**lib/screens/tutor**


**lib/widgets/common**


**lib/widgets/device**


**lib/widgets/staff**


**lib/widgets/tutor**


## B. Optional: 101–150 lines, no unit over 90 — 68 files

These are held up only by fields, constructors and lifecycle methods. They are inside the 100s range you asked for. Do them last, if at all; the list is in `docs/SPLIT_PLAN.md`.

## C. JS

- Done: `index.js`, `service_account.js`, `fees.js` and `admissions.js` are split; every new module is about 105 lines or fewer (283 tests pass).
- Under 120 and fine: `student_account.js`, `admissions_payment.js`, `device_common.js`, `student_recovery.js`, `admissions_form.js`, `admissions_decision.js`.
- `worker/test`: the large files are split, with shared setup in `_*_helpers.js` (283 tests pass). `student_bearer`, `uhpab` and `worker` are split too (`uhpab` uses `setFees`).
- Test files: the rest of `worker/test` and `rules-tests`. `rules-tests` is split into `rules-tests/test/` (30 files plus `_helpers.js`); run it under the emulator in CI to confirm, and 23 Dart test files. Tests are split last: shared helpers go to a file that does not match `*.test.js` / `*_test.dart`.

## Verification log (cuts made by the second agent, commits 82a1f9c, 1327180, 5ade78d)

- `check.py`: analyzer for `test/` identical. For `lib/` the only differences are messages that name a missing Flutter symbol differently because code moved (for example "method not defined for AppTheme" became "function not defined"); they disappear when Flutter is installed.
- `router_guard`: read side by side with the original. Every original block ended with `return null`, so turning each block into a helper and returning its result is the same behaviour. Code copied verbatim.
- `registrar_routes`: the same 27 routes in the same order.
- `resultPdf`: 144 of 144 PDFs byte-identical to the original (see `tool/split_check/pdf_diff`).
- Still to verify: `app_theme`, `timetable_templates`, `staff_creation`, `staff_application_repository`, `student_reentry_repository`, and the repository write methods moved in 5ade78d.
