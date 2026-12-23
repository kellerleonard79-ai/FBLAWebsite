// Two ways an admin can help a member who forgot their password: send the reset
// email, or set a temporary password. For the adviser, only the email works.

const passwordDialog = document.querySelector("#password-dialog");
const passwordForm = document.querySelector("#password-form");
const passwordMessage = document.querySelector("#password-message");
const emailForm = document.querySelector("#email-form");
const emailMessage = document.querySelector("#email-message");

// This is the same email that "Forgot password?" on the login page sends.
async function sendResetEmail() {
  const { error } = await database.auth.resetPasswordForEmail(shownMember.email, {
    redirectTo: `${location.origin}/pages/reset-password.html`,
  });
  if (error) {
    showMessage(emailMessage, "error",
      "Error: the email was not sent. Check your internet, wait a minute, and try again.");
    return false;
  }

  showMessage(emailMessage, "success",
    `Success: a password reset email was sent to ${shownMember.email}.`);
  return false;
}

async function saveTemporaryPassword() {
  const password = passwordForm.elements["temporary-password"].value;
  const errorText = await manageAccount("set-password", shownMember.id, password);
  if (errorText) {
    showMessage(passwordMessage, "error", errorText);
    return false;
  }

  passwordDialog.close();
  showMessage(profileMessage, "success",
    "Success: the password was changed. Give it to the member in person, and ask them " +
    "to choose a new one on their profile page.");
  return false;
}

// js/dialogs.js opens the pop-up for this button.
document.querySelector("#password-button").addEventListener("click", function () {
  passwordForm.reset();
  clearMessage(passwordMessage);
});
document.querySelector("#password-cancel").addEventListener("click", () => passwordDialog.close());
document.querySelector("#delete-button").addEventListener("click", function (event) {
  openDeleteQuestion(shownMember, event.currentTarget);
});

setUpForm(emailForm, emailMessage, sendResetEmail);
setUpForm(passwordForm, passwordMessage, saveTemporaryPassword);
