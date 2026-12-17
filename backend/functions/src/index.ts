// Study Nova Cloud Functions entry point.
// Region must match AppConfig.functionsRegion in the iOS app.
// Each sprint adds the functions it needs.

import { setGlobalOptions } from "firebase-functions/v2";
setGlobalOptions({ region: "europe-west1", maxInstances: 10 });

// Sprint 3: registration with an emailed code
export { sendEmailCode, verifyEmailCode, completeRegistration } from "./auth";
// Sprint 4: forgot password
<<<<<<< HEAD
<<<<<<< Updated upstream
export { resetPasswordWithCode } from "./auth";
=======
export { resetPasswordWithCode } from "./auth";
// Sprint 8: AI generation (Claude)
export { generateStudyMaterial } from "./ai";
// Sprint 10: AI chat
export { chatWithAssistant, deleteChat } from "./ai";
>>>>>>> Stashed changes
=======
export { resetPasswordWithCode } from "./auth";
// Sprint 8: AI generation (Claude)
export { generateStudyMaterial } from "./ai";
>>>>>>> origin/main
