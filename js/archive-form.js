// Opens, fills in, and closes the pop-up form that adds or edits an archive item.
// js/archive-save.js saves it.

const itemDialog = document.querySelector("#item-dialog");
const itemForm = document.querySelector("#item-form");
const itemMessage = document.querySelector("#item-message");
const itemFields = itemForm.elements;
const fileField = itemFields["item-file"];
const linkField = itemFields["item-link"];

// The storage area has the same limit. Checking here saves a long upload.
const largestFile = 20 * 1024 * 1024;

// The item being edited. It is null while adding a new one.
let editedItem = null;

// ---------- Filling in the form ----------

// Members may only choose their own role or a lower one. Roles that cannot use
// the archives are left out, because choosing them would do nothing.
async function showRoleChoices() {
  const { data: roles, error } = await database
    .from("roles")
    .select("name, rank, permissions")
    .order("rank");
  if (error) {
    // The list is loaded next, and it shows a message if the internet is down.
    console.error(error);
    return;
  }

  const ownRole = roles.find((role) => role.name === currentMember.role);
  const choices = roles.filter((role) =>
    role.rank <= ownRole.rank && role.permissions.includes("view_archives"));
  itemFields["item-lowest-role"].replaceChildren(
    ...choices.map((role) => new Option(role.name, role.name)));
}

function showSuggestions(datalist, values) {
  datalist.replaceChildren(...sortUnique(values).map((value) => new Option(value, value)));
}

function clearFieldErrors() {
  itemForm.querySelectorAll(".field-error").forEach((error) => error.textContent = "");
  itemForm.querySelectorAll("[aria-invalid]").forEach((field) => field.removeAttribute("aria-invalid"));
}

// Shows the file field or the link field. Turning the other one off also stops
// js/forms.js from checking it.
function showSourceField() {
  const isFile = itemFields["item-source"].value === "file";
  document.querySelector("#file-field").hidden = !isFile;
  document.querySelector("#link-field").hidden = isFile;
  fileField.disabled = !isFile;
  linkField.disabled = isFile;
}

function checkFileSize() {
  const file = fileField.files[0];
  const isTooBig = file && file.size > largestFile;
  // Any text here makes the browser count the field as wrong.
  fileField.setCustomValidity(isTooBig ? "too big" : "");
}

function prepareForm(item) {
  editedItem = item;
  itemForm.reset();
  clearFieldErrors();
  clearMessage(itemMessage);
  showSuggestions(document.querySelector("#category-choices"), items.map((one) => one.category));
  showSuggestions(document.querySelector("#folder-choices"), items.flatMap(listFolders));

  const hasFile = item !== null && item.file_path !== null;
  fileField.required = !hasFile;
  document.querySelector("#item-file-hint").textContent = hasFile
    ? "Leave this empty to keep the file you have. The limit is 20 MB."
    : "The limit is 20 MB.";
  document.querySelector("#item-dialog-title").textContent = item ? "Edit item" : "Add an item";

  if (item) {
    itemFields["item-title"].value = item.title;
    itemFields["item-description"].value = item.description;
    itemFields["item-category"].value = item.category;
    itemFields["item-folder"].value = item.folder;
    itemFields["item-tags"].value = item.tags.join(", ");
    itemFields["item-lowest-role"].value = item.lowest_role;
    itemFields["item-source"].value = hasFile ? "file" : "link";
    linkField.value = item.link || "";
  }
  showSourceField();
  checkFileSize();
}

function openEditForm(item, button) {
  prepareForm(item);
  button.dataset.opens = "item-dialog";
  openDialog(button);
}

// ---------- Closing the form ----------

// Closing in the middle of a save could mix up two items, so wait until it ends.
function isSaving() {
  return document.querySelector("#item-save").disabled;
}

// ---------- Setup ----------

itemFields["item-source"].addEventListener("change", showSourceField);
fileField.addEventListener("change", checkFileSize);

// js/dialogs.js opens the pop-up for this button.
document.querySelector("#add-button").addEventListener("click", () => prepareForm(null));

document.querySelector("#item-cancel").addEventListener("click", function () {
  if (!isSaving()) {
    itemDialog.close();
  }
});

// The browser sends "cancel" when someone presses Escape.
itemDialog.addEventListener("cancel", function (event) {
  if (isSaving()) {
    event.preventDefault();
  }
});
