// Opens and closes pop-ups. To open one, add data-opens="the-dialog-id" to a button.
// The browser already closes a dialog on Escape and keeps focus inside it.

function openDialog(button) {
  const dialog = document.getElementById(button.dataset.opens);

  // Safari does not focus a button when it is clicked, so we send focus back
  // to the button ourselves. "once" stops old listeners from piling up. "preventScroll"
  // keeps a Success message on the screen instead of moving to the button.
  dialog.addEventListener("close", () => button.focus({ preventScroll: true }),
    { once: true });
  dialog.showModal();
}

// Closing in the middle of a save could mix up two rows, and would hide an error. So
// this keeps the pop-up open until the save ends. js/forms.js turns the save button off
// during a save.
function setUpClosing(dialog, cancelButton) {
  const isSaving = () => dialog.querySelector("button[type='submit']").disabled;

  cancelButton.addEventListener("click", function () {
    if (!isSaving()) {
      dialog.close();
    }
  });
  // The browser sends "cancel" when someone presses Escape, or Back on a phone.
  dialog.addEventListener("cancel", function (event) {
    if (isSaving()) {
      event.preventDefault();
    }
  });
  // Chrome closes the pop-up anyway after a few presses, so stop the key itself too.
  document.addEventListener("keydown", function (event) {
    if (event.key === "Escape" && dialog.open && isSaving()) {
      event.preventDefault();
    }
  });
}

document.querySelectorAll("[data-opens]").forEach(function (button) {
  button.addEventListener("click", () => openDialog(button));
});
