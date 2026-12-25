// The pop-up form where an admin changes a member's details.

const editDialog = document.querySelector("#edit-dialog");
const editForm = document.querySelector("#edit-form");
const editMessage = document.querySelector("#edit-message");
const editFields = editForm.elements;

// Fills the role and position lists from the database, so they always match it. The Edit
// button stays hidden until then. Without the lists, the form would show the wrong role
// and position, and saving it would change them.
async function showEditChoices() {
  const [roles, positions] = await Promise.all([
    database.from("roles").select("name").order("rank"),
    database.from("positions").select("title").order("group_name").order("sort_order"),
  ]);
  if (roles.error || positions.error) {
    showMessage(profileMessage, "error",
      "Error: the edit form could not load. Check your internet and reload the page.");
    return;
  }

  roles.data.forEach((role) => editFields["edit-role"].add(new Option(role.name, role.name)));
  positions.data.forEach((position) =>
    editFields["edit-position"].add(new Option(position.title, position.title)));
  document.querySelector("#edit-tool").hidden = false;
}

function fillEditForm() {
  clearMessage(editMessage);
  editFields["edit-name"].value = shownMember.full_name;
  editFields["edit-number"].value = shownMember.student_number;
  editFields["edit-grade"].value = shownMember.grade || "";
  editFields["edit-position"].value = shownMember.position || "";
  editFields["edit-role"].value = shownMember.role;
  editFields["edit-dues"].value = shownMember.dues_paid ? "paid" : "not-paid";
  editFields["edit-status"].value = shownMember.status;
  // Clears any errors left from the last time this was open.
  checkAllFields(editForm);
}

async function saveDetails() {
  const errorText = await saveMember(shownMember.id, {
    full_name: editFields["edit-name"].value.trim(),
    student_number: editFields["edit-number"].value.trim(),
    grade: Number(editFields["edit-grade"].value),
    // The database uses null, not an empty string, for "no position".
    position: editFields["edit-position"].value || null,
    role: editFields["edit-role"].value,
    dues_paid: editFields["edit-dues"].value === "paid",
    status: editFields["edit-status"].value,
  });
  if (errorText) {
    showMessage(editMessage, "error", errorText);
    return false;
  }

  editDialog.close();
  await showChanges("Success: the changes were saved.");
  showNameAsTitle();
  return false;
}

// js/dialogs.js opens the pop-up for this button.
document.querySelector("#edit-button").addEventListener("click", fillEditForm);
setUpForm(editForm, editMessage, saveDetails);
setUpClosing(editDialog, document.querySelector("#edit-cancel"));
