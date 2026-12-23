// Checks a member in after they scan the QR code at a meeting. If they are not
// logged in, js/permissions.js sends them to log in and then back here.

const checkInMessage = document.querySelector("#check-in-message");
const retryBox = document.querySelector("#retry");

async function checkIn(code) {
  retryBox.hidden = true;
  showMessage(checkInMessage, "info", "Checking you in.");

  const { data: title, error } = await database.rpc("check_in", { scanned_code: code });
  if (!error) {
    showMessage(checkInMessage, "success", `Success: you are checked in to ${title}.`);
    return;
  }

  // P0001 means the database answered and said no to this code.
  if (error.code === "P0001") {
    showMessage(checkInMessage, "error",
      "Error: check-in is closed, or this code is old. Scan the code on the screen again, " +
      "or ask an officer to mark you present.");
    return;
  }

  showMessage(checkInMessage, "error",
    "Error: you are not checked in. Check your internet and try again.");
  retryBox.hidden = false;
}

async function startCheckIn() {
  const member = await memberReady;
  if (!member) {
    return;
  }

  if (!member.permissions.includes("view_meetings")) {
    showOnly(`<h1 class="page-title">Check in</h1>
      <p role="status">Your role cannot check in to meetings.</p>`);
    return;
  }

  const code = new URLSearchParams(location.search).get("code");
  if (!code) {
    showMessage(checkInMessage, "info", "To check in, scan the QR code at the meeting.");
    return;
  }

  document.querySelector("#retry-button").addEventListener("click", () => checkIn(code));
  await checkIn(code);
}

startCheckIn();
