// Study Nova Cloud Functions entry point.
// Region must match AppConfig.functionsRegion in the iOS app.
// Each sprint adds the functions it needs.

import { setGlobalOptions } from "firebase-functions/v2";
setGlobalOptions({ region: "europe-west1", maxInstances: 10 });

// Sprint 3: registration with an emailed code
export { sendEmailCode, verifyEmailCode, completeRegistration } from "./auth";
// Sprint 4: forgot password
export { resetPasswordWithCode } from "./auth";
// Sprint 8: AI generation (Claude)
export { generateStudyMaterial } from "./ai";
// Sprint 10: AI chat
export { chatWithAssistant, deleteChat } from "./ai";
// Sprint 11: create and join groups
export { createGroup, joinGroup } from "./groups";
// Sprint 12: group page actions
export { leaveGroup, removeMember, deleteGroup, shareGenerated } from "./groups";
// Sprint 14: live group quiz
export { hostLiveQuiz, joinLiveQuiz, controlLiveQuiz, submitLiveAnswer } from "./live";
// Sprint 15: trophies and member stats
export { onAttemptCreated } from "./account";
// Sprint 16: profile edits and account deletion
export { updateProfile } from "./auth";
export { deleteAccount } from "./account";
// Admin: totals, feedback and turning accounts off or on
export { adminOverview, adminListUsers, adminListFeedback, adminSetAccount } from "./admin";
