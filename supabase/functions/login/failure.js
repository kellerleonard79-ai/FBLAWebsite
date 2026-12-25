// Chooses what to tell someone whose login failed. It is in its own file so that
// supabase/tests/login.test.js can test it without a real crowd.

// Every other failure gives this same answer. A different one for "no such student
// number" would tell people which numbers are real.
const FAILED_MESSAGE =
  "could not log in. Check your student number and password. " +
  "If you just signed up, confirm your email first.";

// Supabase counts every try, whether the student number is real or not. So this answer
// does not show which numbers are real.
const BUSY_MESSAGE = "too many people are logging in. Wait a minute and try again.";

export function describeFailure(error) {
  // 429 is Supabase's code for too many requests.
  if (error.status === 429) {
    return { status: 429, message: BUSY_MESSAGE };
  }
  return { status: 401, message: FAILED_MESSAGE };
}
