# Study Nova

Study Nova is an iPhone and iPad study app built with SwiftUI and Firebase.
Students upload their course files and AI (Claude) turns them into summaries, flashcards and quizzes.
Students take quizzes on their own or in a live, Kahoot-style group quiz, and track their scores, trophies and daily streak.
Faculty create course groups, share materials and set assignments, and guests can join live quizzes without an account.
The app also has a study planner, a focus timer, a document scanner and an admin screen.

**Course:** IT8108 Mobile Programming · **Section and group:** S4 G1 · **Tutor:** Haetham Alhadad

---

## Contents

1. [Features](#features)
2. [Tech Stack](#tech-stack)
3. [Requirements](#requirements)
4. [Getting Started (App)](#getting-started-app)
5. [Backend (Firebase)](#backend-firebase)
6. [Cloud Functions](#cloud-functions)
7. [Data Structure](#data-structure)
8. [User Roles](#user-roles)
9. [Project Layout](#project-layout)
10. [Sprint Progress](#sprint-progress)
11. [Team Workflow](#team-workflow)
12. [Known Issues](#known-issues)
13. [Team](#team)

---

## Features

**Accounts**
- Register with an email verification code (sent by email, valid for 10 minutes).
- Log in, forgot password with a code, and staying signed in between launches.
- The email address decides if the user is faculty or a student (see [User Roles](#user-roles)).

**Study materials**
- Upload PDF, images, Word (.docx), PowerPoint (.pptx) and text files, up to 25 MB each.
- Preview, rename and delete uploaded files.

**Document scanner**
- Scan paper notes with the camera, or import photos of the pages.
- Reorder, rotate or remove pages and check the recognised text.
- The pages are added to the upload list as one PDF.

**AI generation (Claude)**
- Generate a **summary**, **flashcards** or a **quiz** from one or more files.
- Choose how many items (5 to 30) and the difficulty (Easy, Medium, Hard).
- Results are saved and shown under **Generated Materials** on Home.
- Flashcard study mode remembers which cards you know.

**AI study assistant chat**
- Ask questions and attach your own files so the AI answers from them.
- Chats are saved, titled from the first question, and can be searched, renamed and deleted.

**Groups**
- Faculty create course groups. Students join with a 6-digit code or a QR code.
- Group page with shared files, summaries, flashcards and quizzes that members can open, and a members list.
- Faculty can remove members or delete the group. Students can leave.

**Group assignments**
- Faculty add an assignment with a title, instructions and a due date.
- Students mark it as done with an optional note, or add the due date to their planner.
- Faculty see who finished, who did not and who was late.

**Study planner**
- Month calendar for exams, study sessions and deadlines.
- Reminders arrive as notifications, even when the app is closed.
- The next event is shown on Home.

**Focus timer**
- Focus sessions with short and long breaks, and a daily goal.
- Study Time shows a chart of the last 7 or 30 days.

**Quizzes**
- Quizzes tab listing your generated quizzes with your best score.
- Quiz Setup: choose the number of questions and the time (5 to 120 seconds per question in Group mode).
- Individual quiz with a timer, green ✓ / red ✗ feedback and an explanation for each answer, then a results screen.
- Answers use icons as well as colour, so they are clear without relying on colour alone.

**Live group quiz (Kahoot-style)**
- Host a live quiz from Quiz Setup in Group mode. Players join with a room code or QR code.
- Lobby, questions, answer reveal and scores update in real time for every player.
- Answers are checked and scored on the server, so nobody can cheat.
- Final leaderboard with a podium.

**Guest access**
- Join a live quiz from the Welcome screen with just a name and code, without an account.

**Quiz history, trophies and streaks**
- Quiz History for all quizzes or for one quiz, with a Swift Charts bar chart of recent scores.
- Daily streak shown on Home, and an Achievements screen with the trophy grid.
- Group member stats (quizzes taken, average score) update after every quiz.
- Trophies are awarded automatically by the server:

| Trophy | How to get it |
|---|---|
| First Quiz | Finish your first quiz |
| Perfect Score | Get 100% on a quiz |
| 7-Day Streak | Use the app 7 days in a row |
| Podium | Finish in the top 3 of a live quiz |
| Creator | Generate 5 study materials |
| Team Player | Join a study group |

**User Center (Profile tab)**
- Edit Profile (name, phone, email and password), confirmed with a PIN sent by email. A student cannot become faculty by changing their email.
- Light or dark mode, Quiz History, Study Time, Achievements and Log Out.
- Manage uploaded files and chat history.
- Send Feedback with a star rating.
- Delete Account inside the app, which removes all of the user's data (required by Apple's App Review Guidelines).

**Admin**
- An Admin section in Profile, shown only to the admin.
- Totals of students, faculty, groups, feedback and accounts turned off.
- List of accounts with names and roles, where the admin can turn an account off or on.
- Feedback from users, without the name of who sent it.
- The admin cannot open files, chats, quiz results, emails or phone numbers.

**Home and navigation**
- Home dashboard with quick actions, streak, the next planner event, recent files, generated materials and groups.
- Tabs: Home, Groups, AI Chat, Quizzes and Profile.
- Tab bar on iPhone and an adaptive sidebar layout on iPad.

---

## Tech Stack

| Part | Technology |
|---|---|
| App | Swift, SwiftUI, Swift Charts, iPhone and iPad |
| Login | Firebase Authentication (Email/Password, Anonymous for guests) |
| Database | Cloud Firestore |
| Files | Firebase Storage |
| Scanner | VisionKit and Vision (the text is read on the device) |
| Reminders | Local notifications (UserNotifications) |
| Server code | Cloud Functions for Firebase (v2, Node.js 22, TypeScript), region `europe-west1` |
| Tests | Swift Testing (unit tests) and XCTest (UI tests) |
| AI | Claude API (`claude-opus-5-5`) through the Anthropic SDK |
| Emails | Trigger Email from Firestore extension |
| Packages | Firebase iOS SDK 13.2 (Swift Package Manager) |

---

## Requirements

- A Mac with **Xcode 27.2** or later
- iOS / iPadOS **27.2** or later (simulator or device)
- A real iPhone or iPad to test the QR code scanner and the document scanner camera
- Two simulators or devices to test the live quiz (one hosts, one joins)
- For backend work only: **Node.js 22**, the **Firebase CLI** (`npm install -g firebase-tools`) and access to the Firebase project

---

## Getting Started (App)

1. Clone the repository:
   ```bash
   git clone https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova.git
   cd IT8108-S4G1-Study-Nova
   ```
2. Open the project:
   ```bash
   open StudyNova.xcodeproj
   ```
3. Wait for Xcode to finish **Resolving Package Graph** (it downloads the Firebase packages).
4. `StudyNova/GoogleService-Info.plist` is already included and connects the app to the team's Firebase project. No extra setup is needed.
5. Pick a simulator or device and press **Cmd + R**.
6. Press **Cmd + U** to run the unit and UI tests.

> The app uses the live Firebase project. There is no separate test database, so use test accounts and test files.

---

## Backend (Firebase)

Everything for Firebase is in the `backend` folder.

| File | Contains |
|---|---|
| `firebase.json` | What gets deployed, and the emulator ports |
| `.firebaserc` | The Firebase project ID (`studynova-965c7`) |
| `firestore.rules` | Who can read and write each Firestore collection |
| `firestore.indexes.json` | Indexes for the Firestore queries |
| `storage.rules` | Who can read and upload files in Storage |
| `functions/src/` | Cloud Functions source code |

### First time setup

```bash
firebase login
cd backend/functions
npm install
npm run build
```

### Deploy

From the `backend` folder:

```bash
firebase deploy --only functions                 # Cloud Functions
firebase deploy --only firestore:rules,storage    # security rules
firebase deploy --only firestore:indexes          # indexes
```

Only one member needs to deploy after a backend change is merged into `main`.

### Secrets and extensions (already set up)

These are set once in the Firebase project. They are **not** stored in this repository.

- **Claude API key:** saved as the Firebase secret `ANTHROPIC_API_KEY`. To change it, run `firebase functions:secrets:set ANTHROPIC_API_KEY` and then deploy the functions again.
- **Emails:** the **Trigger Email from Firestore** extension sends verification codes. The functions write a document to the `mail` collection and the extension emails it.
- **Storage reading Firestore:** Storage has permission to read Firestore, so the storage rules can check group membership.
- **Sign-in methods:** Email/Password, and Anonymous for guests, are turned on in Authentication.

### Testing locally with the emulators

The emulators need Java 21 or later.

```bash
cd backend/functions
npm run serve
```

This starts the Auth, Firestore, Functions and Storage emulators. The Emulator UI is shown in the terminal.

---

## Cloud Functions

All functions except `onAttemptCreated` are called from the app (`Functions.functions(region: "europe-west1")`). `sendEmailCode`, `verifyEmailCode` and `resetPasswordWithCode` work before log in. The others need a signed-in user, only `joinLiveQuiz` and `submitLiveAnswer` accept guests, and the admin functions check that the caller is the admin.

| Function | File | What it does |
|---|---|---|
| `sendEmailCode` | auth.ts | Emails a 6-digit code for registration, password reset or profile changes |
| `verifyEmailCode` | auth.ts | Checks the code (5 tries, expires in 10 minutes) |
| `completeRegistration` | auth.ts | Creates the account and profile, and sets the role |
| `resetPasswordWithCode` | auth.ts | Sets a new password after the code is verified |
| `generateStudyMaterial` | ai.ts | Sends the user's files to Claude and saves a summary, flashcards or quiz |
| `chatWithAssistant` | ai.ts | Answers a chat message, using the attached files |
| `deleteChat` | ai.ts | Deletes a chat and its messages |
| `createGroup` | groups.ts | Faculty only: creates a group with a join code |
| `joinGroup` | groups.ts | Joins a group with its 6-digit code |
| `leaveGroup` | groups.ts | A member leaves a group |
| `removeMember` | groups.ts | Faculty removes a member |
| `deleteGroup` | groups.ts | Faculty deletes the group and its data |
| `shareGenerated` | groups.ts | Shares a generated material with a group |
| `hostLiveQuiz` | live.ts | Creates a live quiz room with a code, hiding the answers from players |
| `joinLiveQuiz` | live.ts | Joins a live quiz by code (students and guests) |
| `controlLiveQuiz` | live.ts | Host starts the quiz, reveals answers and moves to the next question |
| `submitLiveAnswer` | live.ts | Checks a player's answer and adds to their score |
| `onAttemptCreated` | account.ts | Runs after each quiz attempt: awards trophies and updates group member stats |
| `updateProfile` | auth.ts | Saves profile changes after the emailed PIN is verified |
| `deleteAccount` | account.ts | Deletes the user's files, data, groups they own and their login |
| `adminOverview` | admin.ts | Admin only: returns the totals |
| `adminListUsers` | admin.ts | Admin only: lists names, roles and whether each account is on |
| `adminListFeedback` | admin.ts | Admin only: lists the feedback without who sent it |
| `adminSetAccount` | admin.ts | Admin only: turns an account off or on, and records it in `adminLog` |

---

## Data Structure

**Firestore**

```
users/{uid}                     private profile: name, email, phone, role, streak, trophyIDs, disabled
  materials/{id}                uploaded file details (file is in Storage)
  generated/{id}                summaries, flashcards and quizzes
  chats/{chatId}                AI chats
    messages/{messageId}
  attempts/{id}                 quiz attempts
  events/{id}                   planner events
  focusSessions/{id}            finished focus sessions
publicProfiles/{uid}            name, role, trophyIDs (visible to other users)
groups/{groupId}                group details and join code
  members/{memberId}
  materials/{id}                files shared with the group
  shared/{id}                   generated materials shared with the group
  assignments/{id}              assignments set by faculty
    submissions/{memberId}      a student's note and the time it was done
liveSessions/{sessionId}        live group quizzes
  players/{playerId}            players and scores
  private/{id}                  correct answers (server only)
feedback/{id}                   feedback sent from the User Center
mail/{id}                       emails waiting to be sent (used by the extension)
adminLog/{id}                   accounts turned off or on, by who and when
emailCodes, verifiedTokens      email verification (server only)
groupCodes, liveCodes           join codes (server only)
```

**Storage**

```
users/{uid}/...                 each user's uploaded files
groups/{groupId}/...            files shared with a group
```

Users can only read and change their own data, and the admin has no extra access in the rules. Group data can only be read by members, and a submission only by the student and the group owner.

---

## User Roles

| Role | Who | Can |
|---|---|---|
| Faculty | Emails ending in `@polytechnic.bh` | Create and manage groups, share materials, set assignments, and use the study tools |
| Student | Any other email, including `@student.polytechnic.bh` | Upload, generate, chat, take quizzes, join groups, do assignments |
| Guest | No account (anonymous sign in) | Join live quizzes only |
| Admin | Set by the team in the Firebase console | See the totals and feedback, and turn accounts off or on |

The role is set by the server when the account is created. It is stored in `users/{uid}.role`, and the app cannot change it. No one can make themselves admin from the app.

---

## Project Layout

```
IT8108-S4G1-Study-Nova/
├── StudyNova/
│   ├── App/                 app entry point and RootView
│   ├── DesignSystem/        colours, fonts, logo and shared components
│   ├── Features/
│   │   ├── Auth/            welcome, login, register, forgot password, guest join
│   │   ├── Chat/            AI chat list and chat screen
│   │   ├── Focus/           focus timer and study time
│   │   ├── Groups/          groups list, create, group page, members, assignments, QR codes
│   │   ├── Home/            tab bar, Home dashboard
│   │   ├── Launch/          boot animation
│   │   ├── Materials/       upload, scan, manage, preview, generate, results, flashcards
│   │   ├── Planner/         study planner and event editor
│   │   ├── Profile/         User Center, Edit Profile, feedback, achievements, admin
│   │   └── Quiz/            quizzes, quiz setup, take quiz, live quiz, history
│   ├── Models/              user, study, group, assignment, planner and focus models
│   ├── Services/            Firebase, auth, materials, AI, groups, quizzes, planner, scanner, admin and more
│   ├── Utilities/           input validators
│   ├── Info.plist           the `studynova` link used by the QR codes
│   └── GoogleService-Info.plist
├── StudyNovaTests/          unit tests
├── StudyNovaUITests/        UI tests
├── StudyNova.xcodeproj
└── backend/                 Firebase rules, indexes and Cloud Functions
```

---

## Sprint Progress

The app was built in four sprints. Each row links to the pull requests that added the work to `main`.

### Sprint 1: Foundation and accounts (4 to 10 December 2026)

| Work | Pull request | Opened by |
|---|---|---|
| Project layout and design system | [#1](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/1) | Habib |
| Boot animation and welcome screen | [#2](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/2) | Mahmood |
| Registration with an emailed code, and the first Cloud Functions | [#3](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/3) | Ebrahim |
| Log in, forgot password and staying signed in | [#6](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/6) | Ali |
| Data models, Firestore and Storage security rules | [#7](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/7) | Ali |

### Sprint 2: Home, uploads and AI generation (12 December 2026)

| Work | Pull request | Opened by |
|---|---|---|
| AI generation backend with Claude, and a fix for the code emails | [#8](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/8) | Habib |
| Tabs, iPad sidebar and Home dashboard | [#9](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/9) | Ebrahim |
| Uploading, previewing and managing files | [#10](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/10) | Mahmood |
| Generate screen | [#11](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/11) | Habib |

### Sprint 3: Study tools, chat, groups and quizzes (15 to 19 December 2026)

| Work | Pull request | Opened by |
|---|---|---|
| Summaries and flashcard study mode, with Home page fixes | [#12](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/12), [#13](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/13), [#14](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/14), [#15](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/15), [#16](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/16), [#18](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/18), [#21](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/21) | Ali |
| AI study assistant chat | [#22](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/22), [#23](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/23) | Ebrahim |
| Study groups: create and join with a code | [#24](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/24) | Ebrahim |
| Group page, members and QR codes | [#25](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/25) | Ebrahim |
| Backend fix: merge conflicts, group functions and file access | [#26](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/26) | Habib |
| Renamed the Home folder so the project can be cloned on Windows | [#27](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/27) | Habib |
| Camera permission and `studynova` link | [#28](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/28) | Habib |
| Quiz setup and individual quizzes | [#29](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/29) | Habib |
| Live group quiz and guest access | [#30](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/30) | Habib |
| Quiz history and achievements screens | [#31](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/31) | Mahmood |
| User Center (Profile tab) | [#32](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/32) | Mahmood |

### Sprint 4: Planner, focus timer, scanner, assignments and admin (from 24 December 2026)

| Work | Pull request | Opened by |
|---|---|---|
| Study planner, reminders, and the Edit Profile, feedback and Delete Account screens | [#33](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/33) | Ebrahim |
| Focus timer and study time | [#34](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/34) | Mahmood |
| Document scanner | [#35](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/35) | Ali |
| Backend for trophies, member stats, profile edits and account deletion | [#36](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/36) | Habib |
| Group assignments, and adding the scanner to the Xcode project | [#37](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/37) | Habib |
| Opening shared summaries, flashcards and quizzes from the group page | [#38](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/38) | Habib |
| Admin role | [#39](https://github.com/HN0714-03596/IT8108-S4G1-Study-Nova/pull/39) | Habib |

The sprint numbers in the code comments (1 to 20) are smaller steps inside these four sprints.

---

## Team Workflow

1. Always start from the latest `main`:
   ```bash
   git switch main
   git pull
   git switch -c YourName-feature
   ```
2. Commit your work on your own branch and push it.
3. Open a pull request into `main` and ask a team member to review it.
4. Before merging, make sure the app builds and there are no merge conflict lines (`<<<<<<<`, `=======`, `>>>>>>>`) left in any file.
5. If the pull request changes the `backend` folder, deploy it after merging (see [Deploy](#deploy)).
6. Run the tests with **Cmd + U** before opening the pull request.

**Rules**
- Never commit API keys or passwords.
- Do not end folder or file names with a space. Windows cannot open them.
- New Swift files must be added to the **StudyNova** target in Xcode.

---

## Known Issues

- **Empty AI reply:** if Claude returns an empty answer in the chat, a blank message is saved.
- **Turned-off accounts:** the app logs the user out, but a login that was already open can still reach the server for up to an hour.

---

## Team

| Name | GitHub |
|---|---|
| Habib Ahmed Habib Nasser | [HN0714-03596](https://github.com/HN0714-03596) |
| Ali Isa | [Ali-isa-study](https://github.com/Ali-isa-study) |
| Ebrahim Ali | [202402329](https://github.com/202402329) |
| Mahmood Alaradi | [fujincode771](https://github.com/fujincode771) |
