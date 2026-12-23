// The "Forgot password?" pop-up on the login page.

const forgotDialog = document.querySelector("#forgot-dialog");
const forgotForm = document.querySelector("#forgot-form");
const forgotMessage = document.querySelector("#forgot-message");

async function sendResetEmail() {
  await database.auth.resetPasswordForEmail(forgotForm.elements["email"].value, {
    redirectTo: `${location.origin}/pages/reset-password.html`,
  });

  // Always the same message, even after an error. A different one could tell
  // people which emails have accounts.
  showMessage(forgotMessage, "success",
    "If that email has an account, we sent a link to it. If nothing comes in a " +
    "few minutes, check your spam folder and your internet, then try again.");
  return false;
}

setUpForm(forgotForm, forgotMessage, sendResetEmail);

document.querySelector("#forgot-close").addEventListener("click", function () {
  forgotDialog.close();
});
