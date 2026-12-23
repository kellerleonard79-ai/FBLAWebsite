// Lets a member choose a new password. The link in the reset email opens this
// page, and Supabase uses that link to sign them in.

const resetForm = document.querySelector("#reset-form");
const resetMessage = document.querySelector("#reset-message");

function findResetError(error) {
  if (error.code === "same_password") {
    return "Error: choose a password that is different from your old one.";
  }
  if (error.code === "weak_password") {
    return "Error: that password is too easy to guess. Choose a longer one.";
  }
  return "Error: your password was not changed. Check your internet and try again.";
}

async function saveNewPassword() {
  const { error } = await database.auth.updateUser({
    password: resetForm.elements["password"].value,
  });
  if (error) {
    showMessage(resetMessage, "error", findResetError(error));
    return false;
  }

  resetForm.hidden = true;
  document.querySelector("#reset-done").hidden = false;
  document.querySelector("#reset-done h2").focus();
  return true;
}

// Shows the form only if the link worked.
async function checkResetLink() {
  const { data } = await database.auth.getSession();
  const linkFailed = location.hash.includes("error");

  if (data.session && !linkFailed) {
    resetForm.hidden = false;
  } else {
    document.querySelector("#reset-expired").hidden = false;
  }
}

setUpForm(resetForm, resetMessage, saveNewPassword);
checkResetLink();
