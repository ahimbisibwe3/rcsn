# Alumni section: plan (nothing built yet)

## 1. Decisions already made (do not reopen without asking the user)

1. An **alumnus** is a student whose status is **Graduated or Completed course**.
2. An alumnus sees the **full academic history and the full fee history** of their own records, read-only.
3. The first version has **group chat**. Groups are made **by the students and alumni themselves**, for anything (a set, a football club, a church group). Chat and groups are open to **active students as well as alumni**, not alumni only.
4. A set is named by **program and set number**, such as "Set 7, CM" (certificate midwifery). **No graduation year** is used. The record already holds `programType` and `setNumber`, so the app can offer "Set 7, CM" as a ready-made group for everyone in it.
5. The Registrar-only thread and one-to-one messages are not in the first version.
6. Groups are **private, like WhatsApp groups**: the creator invites people, and each invited person **accepts or declines**. The creator may instead make a group **open**, which anyone can find and join. A set group ("Set 7, CM") is made by the system and invites everyone in that set; each person accepts or declines.
7. **Staff have no special access to chat.** No staff role (Registrar, Principal, Deputy or any other) can read a group's messages or open a group, with these two exceptions only: a group the creator made **open (public)**, and a group a staff member was **invited to and accepted**, where he is an ordinary member like anyone else. There is no staff moderation screen, no staff reading of reports and no staff power to close a group or remove a member.
8. **No age rule is needed**: no student enters a medical course under 18.

## 2. What exists today

- A student signs in with Google or email (Firebase), is linked to a student number (`student_links/{uid}`) and has a PIN. The Worker finds the student from that link, never from the request.
- Worker paths for fees, results (UHPAB), files and the circular check the person with `student_session.js`. It allows only `STUDYING` statuses (`active`, `retake`, `pushedBack`), so graduates are refused today.
- The app lets only enrolled students into the student screens (`StudentStatus.isEnrolled`).
- A student record has `intake` (such as `JULY26`), `setNumber`, `programType`, `admittedAt` and `status`. It has **no graduation date**.

## 3. Rules that follow from the decisions (confirm if any is wrong)

- **Staff are ordinary users in chat.** The rules have no staff, Registrar or Principal path to any group, member list, invitation or message. A staff member sees only the groups he created, was invited to and accepted, or that are open.
- **Moderation belongs to the group's admin** (its creator, who can make other members admins): remove a message, mute or remove a member, close the group. A member can leave a group, block people from inviting him, and **report** a message to the group's admins. Reports never reach staff.
- **An invitation is not membership.** Nobody sees a group's messages until they accept. A declined invitation cannot be sent again for a while.
- **Who may use chat:** active, retake and pushed-back students, and graduated or completed alumni (staff also, as ordinary members, once invited to a group or joining an open one). Suspended, terminated and on-leave students are out until reinstated.
- **Limits:** a person may create a few groups a day, belong to a limited number of groups, and invite a limited number of people a day.
- **Honest limit:** messages are stored in the school's database, readable by whoever administers the Firebase project, so this is private from the app's users and staff screens, not encrypted end to end.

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
- **Reading:** members only, or anyone for an open group's messages if the creator allows it (rules check the member list and the group's visibility). No staff exception.
- **Posting, creating and joining** go through the Worker (`/chat/...`): it checks the person is an alumnus or studying student, is not muted, the text length, a daily limit on groups made, and a rate limit on messages. The app never writes these itself, so rules can refuse every direct write.
- **Set groups** are created by the system from the records and invite every student and alumnus of that program and set; each accepts or declines.
- **Invitations:** `chat_invites/{uid}_{groupId}` (who invited, state: waiting/accepted/declined). Accepting creates the membership; the Worker does both.
- **Removing:** the group's admin marks a message removed (text hidden) and can mute or remove a member. Members can report a message to the admins.
- **Alerts:** push through the existing device-token code, only for unmuted members.
- **Text only** at first; pictures and files later.
- Members see names only, never phone numbers or email.

## 7. Staff side

- Alumni list with search by set and program (Registrar).
- **None for chat.** Staff have no chat screens beyond the ones every member has. The Registrar's alumni list (by set and program) stays, for records only.

## 8. Order of work

1. Rules for alumni groups, members and messages, with emulator tests.
2. Worker: alumni sign-in check, results, documents, fees opened to alumni, tests.
3. App: alumni stage and home, records screens, fee history.
4. Groups: rules, Worker create/join/send routes, set groups made from the records.
5. App: group list, create and join, chat screen, reports, push alerts, staff moderation screen.
6. Document requests (later).

## 9. Risks

- **Nobody at the school can step in:** with staff shut out, abuse in a group is handled only by that group's admins. A bully who is the admin can only be left or blocked, not removed by the school. Tell members this plainly on the create screen.
- If that proves too risky later, an option is a member choosing to *send* a message to the school; staff would see only what a member sends, never the group.
- Names and class details are shown to group members, so only verified alumni get in.
- Old graduates may have no Firebase account yet; they must first claim their student number like current students do.
- Alumni chat can raise the database bill; messages are small and read only by members.
