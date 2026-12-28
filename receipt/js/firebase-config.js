// ─────────────────────────────────────────────
// Firebase setup (1 baar):
// 1. https://console.firebase.google.com → project banao
// 2. Authentication → Email/Password ON
// 3. Firestore Database → create (test mode, phir rules)
// 4. Project settings → Your apps → Web → config copy
// 5. Neeche REPLACE karo
// ─────────────────────────────────────────────

window.FIREBASE_CONFIG = {
  apiKey: "YOUR_API_KEY",
  authDomain: "YOUR_PROJECT.firebaseapp.com",
  projectId: "YOUR_PROJECT_ID",
  storageBucket: "YOUR_PROJECT.appspot.com",
  messagingSenderId: "YOUR_SENDER_ID",
  appId: "YOUR_APP_ID"
};

// true = Firebase ke bina local demo (same browser only)
// Firebase config daalte hi yeh auto false samjho — neeche check hai
window.USE_DEMO_MODE = String(window.FIREBASE_CONFIG.apiKey).startsWith("YOUR_");
