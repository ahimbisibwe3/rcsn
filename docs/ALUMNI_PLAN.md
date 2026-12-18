# Alumni section: plan (nothing built yet)

## 1. Decisions already made (do not reopen without asking the user)

1. An **alumnus** is a student whose status is **Graduated or Completed course**.
2. An alumnus sees the **full academic history and the full fee history** of their own records, read-only.
3. The first version has **group chat**, including groups for one class of leavers, such as "Alumni of 2019, Set 8, CM" (certificate midwifery). The Registrar-only thread and one-to-one messages are not in the first version.

## 2. What exists today

- A student signs in with Google or email (Firebase), is linked to a student number (`student_links/{uid}`) and has a PIN. The Worker finds the student from that link, never from the request.
- Worker paths for fees, results (UHPAB), files and the circular check the person with `student_session.js`. It allows only `STUDYING` statuses (`active`, `retake`, `pushedBack`), so graduates are refused today.
- The app lets only enrolled students into the student screens (`StudentStatus.isEnrolled`).
- A student record has `intake` (such as `JULY26`), `setNumber`, `programType`, `admittedAt` and `status`. It has **no graduation date**.

## 3. Open points to confirm before building

- **"2019" in a chat name:** the year of admission (the intake, which is on every record) or the year of leaving? Leaving is not stored. Either use the intake year, or add a "graduated in" year that the Registrar enters when marking Graduated or Completed.
- **Who makes the groups:** suggested rule is that the Registrar and Principal create and close groups, and the app offers one for every year + set + program found in the records. Alumni do not create groups.
- **Joining:** suggested rule is that an alumnus is placed in their own group automatically and may also be added to others by staff. He leaves a group by asking staff.

## 4. Access

- Add `ALUMNI = ['graduated', 'completedCourse']` beside `STUDYING` in `worker/src/student_session.js`. Study paths keep refusing alumni; the new alumni paths refuse studying students.
- The app gets an **alumni stage** next to the student stage: after sign-in and PIN an alumnus lands on an Alumni home, not the class screens. A student who graduates moves over by himself when the Registrar changes the status. An alumnus put back to Retake or Active moves back.
- An alumnus never gets staff or tutor access (same rule as students).

## 5. Records (read-only, through the Worker)

New paths, each checked like `/fees` and counted in a quota of their own:

- `POST /alumni/results` : coursework, UHPAB results and published results for every semester, with the PDF the school already builds.
- `POST /alumni/documents` : signed documents and result slips that were given to him.
- Fees: the existing `/fees` check, opened to alumni, shows every record and payment.
- **Later:** "Request a document" (transcript, letter), approved by the Registrar, possibly with a fee.

Nothing is read straight from the database by the app. Records that alumni can see must never be deleted: archived and graduated records stay.

## 6. Group chat

Data:

```
alumni_groups/{groupId}                       name, kind, programType, intake or year, setNumber, status (open/closed), createdBy
alumni_groups/{groupId}/members/{uid}         joinedAt, muted
alumni_groups/{groupId}/messages/{messageId}  uid, name, text (max 1000), createdAt, removed, removedBy
alumni_reports/{id}                           group, message, by, reason (staff only)
```

- **Reading** is allowed for a member of the group and for moderators (Registrar, Principal, Deputy). Rules check the member list.
- **Posting** goes through the Worker (`POST /alumni/groups/{id}/messages`): checks he is an alumnus and a member, not muted, text length and a rate limit, then writes. The app never writes a message itself, so the rules can refuse every direct write.
- **Removing:** staff mark a message removed (text hidden, kept for the record). Members can report. Staff can mute or remove a member.
- **Alerts:** push through the existing device-token code, only for unmuted members.
- **Text only** at first; pictures and files later.
- **Listing members:** names only, no phone numbers or email, unless a person opts in later.

## 7. Staff side

- Alumni list with search by year, set and program (Registrar).
- Create, close and rename groups; add or remove members; moderate (Registrar, Principal).
- The "Mark graduated / completed" actions get the "graduated in" year if that is chosen in section 3.

## 8. Order of work

1. Rules for alumni groups, members and messages, with emulator tests.
2. Worker: alumni sign-in check, results, documents, fees opened to alumni, tests.
3. App: alumni stage and home, records screens, fee history.
4. Groups: Registrar screens (create, add, moderate), rules and Worker send route.
5. App: group list and chat screen, reports, push alerts.
6. Document requests (later).

## 9. Risks

- A chat among people who have left needs moderation from day one; staff need an easy way to remove and mute.
- Names and class details are shown to group members, so only verified alumni get in.
- Old graduates may have no Firebase account yet; they must first claim their student number like current students do.
- Alumni chat can raise the database bill; messages are small and read only by members.
