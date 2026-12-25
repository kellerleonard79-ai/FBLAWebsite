// Signs up new members on the join page. Admins can turn sign-ups off on the Edit
// Site page. The database also refuses new accounts then, not just this page.

const joinForm = document.querySelector("#join-form");
const joinMessage = document.querySelector("#join-message");

// Never say that a student number is already taken. That would tell people
// which numbers belong to members.
function findJoinError(error) {
  if (error.code === "weak_password") {
    return "Error: that password is too easy to guess. Choose a longer one.";
  }
  // 429 means too many tries. One person can cause it, or a whole room of people
  // signing up on the same Wi-Fi.
  if (error.status === 429) {
    return "Error: too many sign-ups at once. If you just signed up, check your email. " +
      "If not, wait five minutes and try again.";
  }
  return "Error: we could not create your account. If you already have one, log in " +
    "instead. If not, check your answers and your internet, then try again. If it " +
    "still does not work, ask an SGA officer for help.";
}

function showClosed() {
  document.querySelector("#join-start").hidden = true;
  document.querySelector("#join-closed").hidden = false;
}

// Returns the error, or null if it worked.
async function sendSignUp() {
  const fields = joinForm.elements;
  const { error } = await database.auth.signUp({
    email: fields["email"].value,
    password: fields["password"].value,
    options: {
      // The database copies these into the members table.
      data: {
        full_name: fields["full-name"].value.trim(),
        student_number: fields["student-number"].value.trim(),
        grade: fields["grade"].value,
      },
      emailRedirectTo: `${location.origin}/pages/login.html`,
    },
  });
  return error;
}

async function signUp() {
  const error = await sendSignUp();
  if (error) {
    // Sign-ups may have been turned off after this page opened.
    const settings = await loadSiteSettings();
    if (settings && !settings.signup_is_open) {
      showClosed();
      document.querySelector("#join-closed h2").focus();
      return true;
    }

    showMessage(joinMessage, "error", findJoinError(error));
    return false;
  }

  document.querySelector("#join-start").hidden = true;
  document.querySelector("#join-done").hidden = false;
  document.querySelector("#join-done h2").focus();
  return true;
}

async function startJoinPage() {
  const settings = await loadSiteSettings();
  if (!settings) {
    showMessage(document.querySelector("#load-message"), "error",
      "Error: this page could not load. Check your internet and reload the page.");
    return;
  }

  if (settings.signup_is_open) {
    document.querySelector("#join-start").hidden = false;
  } else {
    showClosed();
  }
}

setUpForm(joinForm, joinMessage, signUp);
startJoinPage();
