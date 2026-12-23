// Lets members save their own shirt size.

const shirtForm = document.querySelector("#shirt-form");
const shirtMessage = document.querySelector("#shirt-message");

function showShirtSize() {
  shirtForm.elements["shirt-size"].value = shownMember.shirt_size || "";
}

async function saveShirtSize() {
  const { error } = await database.rpc("save_shirt_size", {
    new_size: shirtForm.elements["shirt-size"].value,
  });
  if (error) {
    showMessage(shirtMessage, "error",
      "Error: your shirt size was not saved. Check your internet and try again.");
    return false;
  }

  await loadProfile(shownMember.id);
  showMessage(shirtMessage, "success", "Success: your shirt size was saved.");
  return false;
}

setUpForm(shirtForm, shirtMessage, saveShirtSize);
