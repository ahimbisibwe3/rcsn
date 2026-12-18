# Alumni section: plan (nothing built yet)

## 1. Decisions already made (do not reopen without asking the user)

1. An **alumnus** is a student whose status is **Graduated or Completed course**.
2. An alumnus sees the **full academic history and the full fee history** of their own records, read-only.
3. The first version has **group chat**. Groups are made **by the students and alumni themselves**, for anything (a set, a football club, a church group). Chat and groups are open to **active students as well as alumni**, not alumni only.
4. A set is named by **program and set number**, such as "Set 7, CM" (certificate midwifery). **No graduation year** is used. The record already holds `programType` and `setNumber`, so the app can offer "Set 7, CM" as a ready-made group for everyone in it.
5. The Registrar-only thread and one-to-one messages are not in the first version.

## 2. What exists today

- A student signs in with Google or email (Firebase), is linked to a student number (`student_links/{uid}`) and has a PIN. The Worker finds the student from that link, never from the request.
- Worker paths for fees, results (UHPAB), files and the circular check the person with `student_session.js`. It allows only `STUDYING` statuses (`active`, `retake`, `pushedBack`), so graduates are refused today.
- The app lets only enrolled students into the student screens (`StudentStatus.isEnrolled`).
- A student record has `intake` (such as `JULY26`), `setNumber`, `programType`, `admittedAt` and `status`. It has **no graduation date**.

## 3. Open points to confirm before building

Suggested defaults, to be confirmed:

- **Joining:** a group is either **open** (anyone with an account can find and join it) or **private** (join by invitation from a member or by the creator's approval). The creator picks.
- **Who may use chat:** active, retake and pushed-back students, and graduated or completed alumni. Suspended, terminated and on-leave students are out until reinstated.
- **Moderation:** the creator is the group's admin and can remove messages and members. **Staff (Registrar, Principal, Deputy) can see and moderate every group**, and users are told so on the create screen.
- **Set groups:** "Set 7, CM" style groups are made by the system from the records, so everyone in the set joins on their own and nobody can be left out or can impersonate a set.
- **Limits:** a person may create a few groups a day and belong to a limited number of groups.

## 4. Access

- **Chat** uses a new Worker check, `chatMember`, allowing both lists below, so studying students and alumni use the same chat code.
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

## 6. Group chat (alumni and active students)

Data:

```
chat_groups/{groupId}                       name, kind (set/custom), visibility (open/private), programType and setNumber for set groups, createdBy, status (open/closed)
chat_groups/{groupId}/members/{uid}         role (admin/member), joinedAt, muted, name
chat_groups/{groupId}/messages/{messageId}  uid, name, text (max 1000), createdAt, removed, removedBy
chat_reports/{id}                           group, message, by, reason (staff only)
```

- **Names:** a message shows the person's name from the school record, never a typed name, so nobody can pose as someone else.
- **Reading:** members, and staff moderators. Rules check the member list.
- **Posting, creating and joining** go through the Worker (`/chat/...`): it checks the person is an alumnus or studying student, is not muted, the text length, a daily limit on groups made, and a rate limit on messages. The app never writes these itself, so rules can refuse every direct write.
- **Set groups** are created by the system from the records, with every student and alumnus of that program and set as members.
- **Removing:** the creator and staff mark a message removed (text hidden, kept for the record). Members can report. Staff and the group's admin can mute or remove a member. Staff can close a group.
- **Alerts:** push through the existing device-token code, only for unmuted members.
- **Text only** at first; pictures and files later.
- Members see names only, never phone numbers or email.

## 7. Staff side

- Alumni list with search by set and program (Registrar).
- See every group, read it, close it, remove members and messages, and review reports (Registrar, Principal, Deputy).

## 8. Order of work

1. Rules for alumni groups, members and messages, with emulator tests.
2. Worker: alumni sign-in check, results, documents, fees opened to alumni, tests.
3. App: alumni stage and home, records screens, fee history.
4. Groups: rules, Worker create/join/send routes, set groups made from the records.
5. App: group list, create and join, chat screen, reports, push alerts, staff moderation screen.
6. Document requests (later).

## 9. Risks

- **Anyone can make a group, so moderation matters from day one:** staff need an easy way to read, remove and mute, and members need a report button.
- **Some active students may be under 18** (certificate programs). Check the age rule for the school before opening chat to them; at least keep private groups visible to staff and have no one-to-one messages.
- Private groups that staff can read must be told to members, in plain words.
- Names and class details are shown to group members, so only verified alumni get in.
- Old graduates may have no Firebase account yet; they must first claim their student number like current students do.
- Alumni chat can raise the database bill; messages are small and read only by members.
