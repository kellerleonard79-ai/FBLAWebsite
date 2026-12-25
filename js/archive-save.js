// Saves the item in the pop-up form, and uploads its file.
// js/archive-form.js must load first, because it has the form and its fields.

// ---------- Reading the form ----------

// Splits text into a list, without extra spaces or empty parts.
function splitText(text, separator) {
  return text.split(separator).map((part) => part.trim()).filter((part) => part !== "");
}

function readDetails() {
  return {
    title: itemFields["item-title"].value.trim(),
    description: itemFields["item-description"].value.trim(),
    category: itemFields["item-category"].value.trim(),
    folder: splitText(itemFields["item-folder"].value, "/").join("/"),
    // Lowercase, so "Fall" and "fall" are the same tag.
    tags: [...new Set(splitText(itemFields["item-tags"].value.toLowerCase(), ","))],
    lowest_role: itemFields["item-lowest-role"].value,
  };
}

// ---------- Saving ----------

const archiveFiles = database.storage.from("archives");

// The database requires a file to be in the folder of whoever added the item. An
// admin can edit someone else's item, so this is not always the current member.
function makeFilePath(file) {
  const folder = editedItem ? editedItem.added_by : currentMember.id;
  return `${folder}/${makeSafeName(file)}`;
}

function showSaveError() {
  showMessage(itemMessage, "error",
    "Error: this item was not saved. Check your internet and try again. If it still does " +
    "not work, reload the page.");
}

// Uploads the new file, if there is one, and adds its place to the row. Returns true if
// it worked.
async function addFileOrLink(row, newFile) {
  if (newFile) {
    showMessage(itemMessage, "info", "Uploading the file. This may take a minute.");
    row.file_path = makeFilePath(newFile);
    row.link = null;
    const { error } = await archiveFiles.upload(row.file_path, newFile);
    return !error;
  }

  if (itemFields["item-source"].value === "link") {
    row.file_path = null;
    row.link = linkField.value;
  }
  return true;
}

// Deletes the file that the item had before. Returns true if no old file is left behind.
async function removeOldFile(row) {
  const oldPath = editedItem && editedItem.file_path;
  // file_path is only in the row when the file or link changed.
  if (!oldPath || !("file_path" in row)) {
    return true;
  }
  const { data, error } = await archiveFiles.remove([oldPath]);
  return !error && data.length > 0;
}

async function saveItem() {
  const row = readDetails();
  const newFile = itemFields["item-source"].value === "file" ? fileField.files[0] : null;
  if (!(await addFileOrLink(row, newFile))) {
    showSaveError();
    return false;
  }

  const { error } = await saveRow("archive_items", row, editedItem);
  if (error) {
    // Do not leave behind a file that no item uses.
    if (newFile) {
      await archiveFiles.remove([row.file_path]);
    }
    showSaveError();
    return false;
  }

  const isOldFileGone = await removeOldFile(row);
  itemDialog.close();
  if (isOldFileGone) {
    await showChanges("success", "Success: the item was saved.");
  } else {
    await showChanges("error",
      "Error: the item was saved, but its old file is still in storage. Tell an admin.");
  }
  return false;
}

setUpForm(itemForm, itemMessage, saveItem);
