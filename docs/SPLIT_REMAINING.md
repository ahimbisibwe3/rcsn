# Remaining splits (hand-off)

State of branch `refactor-split-files` after the Dart, worker and rules stages. Verified with `tool/split_check/check.py`: analyzer output for `lib/` and `test/` is identical to the original commit `7560256`, and the only added code lines are closing braces of new extensions.

## Already split (nothing to do)

- `firestore/*.rules` fragments; `firestore.rules` rebuilds byte-identical.
- `worker/src`: 16 files split into 66 modules (283 tests pass).
- `lib/providers`: `auth_provider`, `student_provider`, `structure_provider`, `tutor_provider` and `auth_role_resolution` are split. They are now 94–133 lines each, held up only by fields, constructors and `@override` methods, which must stay in the class.
- All of `lib/data/models`, `lib/data/repositories`, `lib/data/services`, `lib/screens/**` and `lib/widgets` had every movable member and every large sibling class moved to part files.

## How to work (rules for any agent)

1. Move or cut only. No behaviour change, no renames of public API, no new dependencies.
2. Use `part` / `part of` (same library) and private or public `extension` blocks in a part file, as the existing splits do. Do not move a public method of a public class if a file that calls it does not import the file that declares it: the extension would not be visible. `check.py` finds these.
3. Cutting a long method means turning blocks of its body into named private functions, methods or private widgets with the same code, called in the same order. Copy the lines unchanged.
4. After each folder run `DART=<path to dart> python3 tool/split_check/check.py`. It must end with `RESULT: IDENTICAL`. Then commit with `[skip ci]` to the branch.
5. Dart SDK without Flutter (enough for the check): download `dart-sdk` from conda-forge (`https://conda.anaconda.org/conda-forge/linux-64/`), unpack it, and create a file named `version` containing the version number at the SDK root.

## A. Needs a cut (one unit is longer than ~90 lines, or the file is over 150) — 58 files


**lib/core/router**

- `core/router/router_guard_router_guard.dart` 313 lines: cut `routerGuard` (310 lines, top-level) into helpers
- `core/router/routes/registrar_routes_registrar_routes.dart` 134 lines: cut `registrarRoutes` (131 lines, top-level) into helpers

**lib/core/theme**

- `core/theme/app_theme.dart` 108 lines: cut `_buildTheme` (93 lines, member of AppTheme) into helpers

**lib/core/utils**

- `core/utils/result_pdf_result_pdf.dart` 161 lines: cut `resultPdf` (158 lines, top-level) into helpers

**lib/data/models**

- `data/models/pending_action_pending_type.dart` 106 lines: an enum, cannot be split: leave as is (103 lines)
- `data/models/timetable_templates_build_template.dart` 110 lines: cut `buildTemplate` (107 lines, top-level) into helpers
- `data/models/uhpab_attempt.dart` 166 lines: over 150: move sibling classes to parts, or cut the longest unit `sat` (25 lines)

**lib/data/repositories**

- `data/repositories/staff_application_repository.dart` 211 lines: over 150: move sibling classes to parts, or cut the longest unit `approve` (68 lines)
- `data/repositories/staff_creation.dart` 149 lines: cut `createStaff` (144 lines, member of StaffCreation) into helpers
- `data/repositories/staff_repository.dart` 283 lines: over 150: move sibling classes to parts, or cut the longest unit `updateDetails` (42 lines)
- `data/repositories/student_reentry_repository.dart` 150 lines: cut `reenter` (113 lines, member of StudentReentryRepository) into helpers
- `data/repositories/student_repository.dart` 224 lines: over 150: move sibling classes to parts, or cut the longest unit `createStudentRecord` (71 lines)
- `data/repositories/tutor_repository.dart` 239 lines: over 150: move sibling classes to parts, or cut the longest unit `assignTutorToSubject` (32 lines)
- `data/repositories/uhpab_attempt_repository.dart` 194 lines: over 150: move sibling classes to parts, or cut the longest unit `part` (47 lines)

**lib/data/services**

- `data/services/auth_service.dart` 219 lines: over 150: move sibling classes to parts, or cut the longest unit `reauthenticate` (31 lines)
- `data/services/deputy_request_executor_apply.dart` 122 lines: cut `apply` (117 lines, member of DeputyRequestExecutorApply) into helpers
- `data/services/pending_action_executor_apply2.dart` 199 lines: cut `_apply` (194 lines, member of PendingActionExecutorApply77) into helpers
- `data/services/student_account_api.dart` 342 lines: over 150: move sibling classes to parts, or cut the longest unit `_send` (46 lines)

**lib/providers**

- `providers/auth_role_resolution.dart` 134 lines: cut `_onAuthStateChanged` (127 lines, member of AuthRoleResolution) into helpers

**lib/screens/admin**

- `screens/admin/structure/structure_lists.dart` 106 lines: cut `_buildSubjectList` (99 lines, member of _StructureLists) into helpers
- `screens/admin/students/admin_students_screen.dart` 164 lines: over 150: move sibling classes to parts, or cut the longest unit `build` (73 lines)
- `screens/admin/students/student_detail_screen.dart` 275 lines: cut `build` (212 lines, member of _StudentDetailScreenState) into helpers
- `screens/admin/students/student_list.dart` 141 lines: cut `_buildStudentList` (136 lines, member of _StudentList) into helpers
- `screens/admin/tutors/tutor_tile.dart` 115 lines: cut `build` (93 lines, member of TutorTile) into helpers

**lib/screens/bursar**

- `screens/bursar/add/bursar_add_fee_screen.dart` 178 lines: over 150: move sibling classes to parts, or cut the longest unit `build` (88 lines)
- `screens/bursar/dashboard/bursar_dashboard_screen.dart` 162 lines: cut `build` (128 lines, member of _BursarDashboardScreenState) into helpers
- `screens/bursar/detail/bursar_fee_detail_screen.dart` 171 lines: cut `build` (121 lines, member of _BursarFeeDetailScreenState) into helpers

**lib/screens/director**

- `screens/director/director_people_screen.dart` 144 lines: cut `build` (97 lines, member of _DirectorPeopleScreenState) into helpers

**lib/screens/notices**

- `screens/notices/notification_compose_screen.dart` 152 lines: cut `build` (109 lines, member of _NotificationComposeScreenState) into helpers

**lib/screens/principal**

- `screens/principal/reports/release_report_screen.dart` 169 lines: cut `build` (100 lines, member of _ReleaseReportScreenState) into helpers
- `screens/principal/staff/edit_staff_dialog.dart` 150 lines: cut `build` (92 lines, member of _EditStaffDialogState) into helpers
- `screens/principal/staff/positions_dialog.dart` 158 lines: cut `build` (125 lines, member of _PositionsDialogState) into helpers

**lib/screens/public**

- `screens/public/admission/apply_screen.dart` 289 lines: over 150: move sibling classes to parts, or cut the longest unit `build` (41 lines)
- `screens/public/public_compose_screen.dart` 226 lines: cut `build` (175 lines, member of _PublicComposeScreenState) into helpers
- `screens/public/public_post_detail_screen.dart` 143 lines: cut `build` (108 lines, member of _PublicPostDetailScreenState) into helpers

**lib/screens/registrar**

- `screens/registrar/admissions/admission_detail_screen.dart` 175 lines: cut `build` (121 lines, member of _AdmissionDetailScreenState) into helpers
- `screens/registrar/admissions/admit_applicant_screen.dart` 151 lines: over 150: move sibling classes to parts, or cut the longest unit `build` (75 lines)
- `screens/registrar/bio/student_bio_screen.dart` 153 lines: over 150: move sibling classes to parts, or cut the longest unit `build` (83 lines)
- `screens/registrar/reentry/reentry_form.dart` 153 lines: cut `build` (105 lines, member of ReentryForm) into helpers
- `screens/registrar/signed/signed_document_body.dart` 143 lines: cut `_buildBody` (138 lines, member of _SignedDocumentBody) into helpers
- `screens/registrar/student_number/student_number_format_screen.dart` 155 lines: cut `build` (106 lines, member of _StudentNumberFormatScreenState) into helpers
- `screens/registrar/timetables/timetable_details_dialog.dart` 152 lines: cut `build` (101 lines, member of _DetailsDialogState) into helpers
- `screens/registrar/timetables/timetable_editor_screen.dart` 237 lines: cut `build` (157 lines, member of _TimetableEditorScreenState) into helpers
- `screens/registrar/uhpab/uhpab_publish_screen_content.dart` 134 lines: cut `_content` (128 lines, member of _UhpabPublishScreenStateContent) into helpers
- `screens/registrar/uhpab/uhpab_screen.dart` 132 lines: cut `build` (95 lines, member of _UhpabScreenState) into helpers

**lib/screens/staff**

- `screens/staff/auth/staff_register_screen.dart` 224 lines: cut `build` (131 lines, member of _StaffRegisterScreenState) into helpers
- `screens/staff/home/staff_home_screen.dart` 202 lines: cut `build` (131 lines, member of _StaffHomeScreenState) into helpers

**lib/screens/student**

- `screens/student/account_inactive/student_account_inactive_screen.dart` 117 lines: cut `build` (101 lines, member of StudentAccountInactiveScreen) into helpers
- `screens/student/dashboard/student_dashboard_screen.dart` 181 lines: cut `build` (146 lines, member of _StudentDashboardScreenState) into helpers
- `screens/student/settings/student_settings_screen.dart` 150 lines: cut `build` (126 lines, member of StudentSettingsScreen) into helpers
- `screens/student/start/student_sign_in_view.dart` 156 lines: cut `build` (114 lines, member of _StudentSignInViewState) into helpers
- `screens/student/subject/student_subject_screen.dart` 165 lines: cut `build` (122 lines, member of _StudentSubjectScreenState) into helpers

**lib/screens/tutor**

- `screens/tutor/subject/tutor_subject_screen.dart` 194 lines: cut `build` (150 lines, member of _TutorSubjectScreenState) into helpers
- `screens/tutor/upload/tutor_upload_screen.dart` 207 lines: cut `build` (134 lines, member of _TutorUploadScreenState) into helpers

**lib/widgets/common**

- `widgets/common/auth_scaffold.dart` 161 lines: over 150: move sibling classes to parts, or cut the longest unit `theme` (80 lines)

**lib/widgets/device**

- `widgets/device/device_access_flow.dart` 294 lines: over 150: move sibling classes to parts, or cut the longest unit `showCodeDialog` (52 lines)

**lib/widgets/staff**

- `widgets/staff/section_drawers_app_drawer.dart` 281 lines: cut `appDrawer` (278 lines, top-level) into helpers

**lib/widgets/tutor**

- `widgets/tutor/tutor_drawer.dart` 132 lines: cut `build` (110 lines, member of TutorDrawer) into helpers

## B. Optional: 101–150 lines, no unit over 90 — 68 files

These are held up only by fields, constructors and lifecycle methods. They are inside the 100s range you asked for. Do them last, if at all; the list is in `docs/SPLIT_PLAN.md`.

## C. JS

- `worker/src/index.js` 410 (one 233-line `handle` function: cut it per route group), `service_account.js` 240, `fees.js` 163 (loose code between the imports and the first function: move it to the top of the file's first module first), `admissions.js` 152 (one 106-line router).
- Under 120 and fine: `student_account.js`, `admissions_payment.js`, `device_common.js`, `student_recovery.js`, `admissions_form.js`, `admissions_decision.js`.
- Test files: 17 over 100 lines in `worker/test` and `rules-tests` (`rules-tests/firestore.rules.test.js` is 6,204 lines), and 23 Dart test files. Tests are split last: shared helpers go to a file that does not match `*.test.js` / `*_test.dart`.
