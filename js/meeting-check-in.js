// Opens and closes check-in for one meeting, and shows its QR code.
// vendor/qrcode.js must load first, because it draws the code.

const openForm = document.querySelector("#open-check-in-form");
const closeForm = document.querySelector("#close-check-in-form");

// js/meeting-attendance.js loads new check-ins only while this is true.
let isCheckInOpen = false;

// The link holds a secret code, so the page never shows it as text.
function drawQrCode(code) {
  const drawing = qrcode(0, "M");
  drawing.addData(`${location.origin}/pages/check-in.html?code=${code}`);
  drawing.make();
  document.querySelector("#qr-code").src = drawing.createDataURL(8);
}

// "openCode" has the code and the closing time. It is null when check-in is closed.
function showCheckIn(openCode) {
  isCheckInOpen = openCode !== null;
  document.querySelector("#check-in-open").hidden = !isCheckInOpen;
  document.querySelector("#check-in-closed").hidden = isCheckInOpen;

  if (isCheckInOpen) {
    drawQrCode(openCode.code);
    const time = new Date(openCode.closes_at).toLocaleTimeString("en-US", { timeStyle: "short" });
    document.querySelector("#closing-time").textContent = `Check-in closes at ${time}.`;
  }
}

// The form that was used is now hidden, so this moves keyboard focus to the title.
async function showCheckInChange(error, text) {
  if (error) {
    showMessage(attendanceMessage, "error", saveErrorText);
    return;
  }

  showMessage(attendanceMessage, "success", text);
  await loadAttendance();
  focusHeading(attendanceTitle, attendanceMessage);
}

async function openCheckIn() {
  const { error } = await database.rpc("open_check_in", {
    which_meeting: attendanceMeetingId,
    minutes: openForm.elements["check-in-minutes"].value,
  });
  await showCheckInChange(error, "Success: check-in is open.");
  return false;
}

async function closeCheckIn() {
  const { error } = await database.rpc("close_check_in", { which_meeting: attendanceMeetingId });
  await showCheckInChange(error, "Success: check-in is closed.");
  return false;
}

setUpForm(openForm, attendanceMessage, openCheckIn);
setUpForm(closeForm, attendanceMessage, closeCheckIn);
