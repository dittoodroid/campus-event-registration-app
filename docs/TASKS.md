# Team tasks

**Deadline: Thursday 7 January 2027, 11:59 PM (MYT).** One submission per group on iTa'leEM.

## Where we are (1 January)

| Part | Owner | Status |
|---|---|---|
| Flutter starter and Firebase setup | Abbas | Done |
| Event list and event details (FR04, FR05) | Firdaus | Merged |
| Sign-up, login, logout, profile (FR01-FR03) | Abbas | To do |
| Registration and My Registrations (FR06-FR08) | Hazim | To do |
| Security Rules and bottom tabs (not yet deployed), integration, testing | Adib | In progress |

## Suggested dates

| By | Goal |
|---|---|
| Mon 4 Jan | Abbas and Hazim open pull requests |
| Tue 5 Jan | Everything merged, integration and TC01-TC06 testing |
| Wed 6 Jan | Record video, finish report |
| Thu 7 Jan | Final check and submit |

## Abbas: authentication and profile

Branch: `feature/auth-screens`

Files: `lib/services/auth_service.dart`, `lib/screens/profile_screen.dart`, sign-up and login screens.

- [ ] Sign up with name, email and password (6+ characters), with validation
- [ ] Log in and log out, with clear error messages
- [ ] Profile screen showing name and email
- [ ] After logout, the Back button must not reopen the app
- [ ] Replace the temporary `lib/screens/catalogue_sign_in.dart`

## Hazim: registration

Branch: `feature/registration`

Files: `lib/models/registration.dart`, `lib/services/registration_service.dart`, `lib/screens/my_registrations_screen.dart`, Register button in `lib/screens/event_details_screen.dart`.

- [ ] Register inside a Firestore transaction, document ID `userId_eventId`
- [ ] Second attempt shows `You are already registered`
- [ ] Late attempt shows `Registration closed`
- [ ] My Registrations lists only the signed-in student's records
- [ ] Cancel with a confirmation dialog, plus loading, success and error feedback

## Firdaus: event catalogue

Merged. Remaining:

- [ ] Prepare your video part (list, details, Firestore retrieval, loading and error states)
- [ ] Optional: search or filter by title or category (FR09)

## Adib: integration, rules and testing

Branch: `feature/integration`

- [x] `firestore.rules`: signed-in users only, own registrations only, deadline checked with server time
- [ ] Prove the rules in the Firebase Rules Playground
- [x] Bottom navigation: Events, My Registrations, Profile
- [ ] Shared error and offline messages
- [ ] Run TC01-TC06 and fix bugs

## Shared data (agree before coding)

`events/{eventId}` (already in use): `title`, `category`, `description`, `venue`, `dateTime`, `registrationDeadline`

`registrations/{userId_eventId}` (proposed): `userId`, `eventId`, `status` (`active` or `cancelled`), `createdAt`, `updatedAt`

Profile (proposed): use the Firebase Auth `displayName` and `email`, with no extra collection.

The Security Rules require exactly these five fields. Write `createdAt` and `updatedAt` with `FieldValue.serverTimestamp()`, cancel by changing `status`, and filter lists with `where('userId', isEqualTo: uid)`.

**Cancellation (decided): soft-cancel, following BR05.**

- Cancel sets `status` to `cancelled`. The record is not deleted.
- My Registrations shows only `active` records.
- Registering again before the deadline sets the same record back to `active`.

FR08 in our proposal says the registration is removed from Firestore, so explain this change in Section 2 of the report and confirm it with the lecturer.

## Everyone

- [ ] Write your own part of the report (updated Deliverable 3 template)
- [ ] Demonstrate and explain your own code in the 12-15 minute group video (this is your individual 5%)
- [ ] Record any borrowed code, assets or permitted AI help for the report
