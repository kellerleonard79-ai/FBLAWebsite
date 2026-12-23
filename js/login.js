// Signs members in on the login page.

const loginForm = document.querySelector("#login-form");
const loginMessage = document.querySelector("#login-message");

function leaveLoginPage() {
  // js/permissions.js saves the page that sent the member here.
  const page = sessionStorage.getItem("returnTo") || "/pages/dashboard.html";
  sessionStorage.removeItem("returnTo");
  location.replace(page);
}

async function logIn() {
  // The login function finds the email for a student number on the server, so
  // this page never sees it.
  const { data: tokens, error } = await database.functions.invoke("login", {
    body: {
      studentNumber: loginForm.elements["student-number"].value.trim(),
      password: loginForm.elements["password"].value,
    },
  });

  // 401 means the server answered and said no.
  if (error && error.context.status === 401) {
    const answer = await error.context.json();
    showMessage(loginMessage, "error", `Error: ${answer.error}`);
    return false;
  }

  if (error || (await database.auth.setSession(tokens)).error) {
    showMessage(loginMessage, "error",
      "Error: could not reach the server. Check your internet and try again.");
    return false;
  }

  leaveLoginPage();
  return true;
}

// The link in the "confirm your email" message also opens this page. If it
// worked, Supabase has already signed the member in.
async function checkArrival() {
  const { data } = await database.auth.getSession();

  if (data.session) {
    leaveLoginPage();
  } else if (location.hash.includes("error")) {
    showMessage(loginMessage, "error",
      "Error: that link is old or was already used. Try to log in. If you " +
      "cannot, sign up again with the same email to get a new link.");
  }
}

setUpForm(loginForm, loginMessage, logIn);
checkArrival();
