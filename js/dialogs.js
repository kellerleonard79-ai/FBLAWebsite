// Opens pop-ups. To use it, add data-opens="the-dialog-id" to a button.
// The browser already closes a dialog on Escape and keeps focus inside it.

function openDialog(button) {
  const dialog = document.getElementById(button.dataset.opens);

  // Safari does not focus a button when it is clicked, so we send focus back
  // to the button ourselves. "once" stops old listeners from piling up.
  dialog.addEventListener("close", () => button.focus(), { once: true });
  dialog.showModal();
}

document.querySelectorAll("[data-opens]").forEach(function (button) {
  button.addEventListener("click", () => openDialog(button));
});
