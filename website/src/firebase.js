import { initializeApp } from 'firebase/app';
import { getAuth } from 'firebase/auth';
import { getFirestore } from 'firebase/firestore';

// Set these as VITE_FIREBASE_* variables (website/.env locally, Environment Variables on Vercel).
// See .env.example. Access is enforced by the Firestore security rules.
const env = import.meta.env;
const firebaseConfig = {
  apiKey: env.VITE_FIREBASE_APIKEY,
  authDomain: env.VITE_FIREBASE_AUTHDOMAIN,
  projectId: env.VITE_FIREBASE_PROJECTID,
  storageBucket: env.VITE_FIREBASE_STORAGEBUCKET,
  messagingSenderId: env.VITE_FIREBASE_MESSAGINGSENDERID,
  appId: env.VITE_FIREBASE_APPID,
};

const app = initializeApp(firebaseConfig);
export const auth = getAuth(app);
export const db = getFirestore(app);
