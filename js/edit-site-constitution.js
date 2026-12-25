// Uploads a new constitution file, and deletes the old one.

const constitutionForm = document.querySelector("#constitution-form");
const constitutionMessage = document.querySelector("#constitution-message");
const constitutionField = document.querySelector("#constitution-file");

// The storage area has the same limit and types. Checking here saves a long upload.
const largestConstitution = 10 * 1024 * 1024;

const constitutionTypes = {
  pdf: "application/pdf",
  doc: "application/msword",
  docx: "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
};

// The file that visitors can open now. It is null if there is none.
let constitutionPath = null;

function showConstitution(settings) {
  constitutionPath = settings.constitution_path;
  const hasFile = constitutionPath !== null;
  document.querySelector("#no-constitution").hidden = hasFile;
  document.querySelector("#current-constitution").hidden = !hasFile;
  if (hasFile) {
    document.querySelector("#constitution-link").href = findConstitutionAddress(settings);
  }
}

// Gives "pdf" for "Rules.PDF".
function findFileEnding(file) {
  return file.name.split(".").pop().toLowerCase();
}

function checkConstitutionFile() {
  const file = constitutionField.files[0];
  const isWrong = file &&
    (file.size > largestConstitution || !(findFileEnding(file) in constitutionTypes));
  // Any text here makes the browser count the field as wrong.
  constitutionField.setCustomValidity(isWrong ? "wrong file" : "");
}

async function saveConstitution() {
  const files = database.storage.from("constitution");
  const file = constitutionField.files[0];
  const ending = findFileEnding(file);
  const oldPath = constitutionPath;
  // The time makes a new name, so browsers do not show a saved copy of the old file.
  const newPath = `constitution-${Date.now()}.${ending}`;

  showMessage(constitutionMessage, "info", "Uploading the file. This may take a minute.");
  // Some computers do not know the type of a Word file, so we set it ourselves.
  const typedFile = new Blob([file], { type: constitutionTypes[ending] });
  const { error: uploadError } = await files.upload(newPath, typedFile);
  if (uploadError) {
    showConstitutionError();
    return false;
  }

  const { error } = await saveSettingsRow({ constitution_path: newPath });
  if (error) {
    // Do not leave behind a file that the website does not use.
    await files.remove([newPath]);
    showConstitutionError();
    return false;
  }

  constitutionForm.reset();
  showConstitution({ constitution_path: newPath });
  await removeOldConstitution(files, oldPath);
  return false;
}

function showConstitutionError() {
  showMessage(constitutionMessage, "error",
    "Error: the constitution was not saved. Check your internet and try again. If it still " +
    "does not work, reload the page.");
}

async function removeOldConstitution(files, oldPath) {
  if (oldPath) {
    const { data, error } = await files.remove([oldPath]);
    if (error || data.length === 0) {
      showMessage(constitutionMessage, "error",
        "Error: the new constitution was saved, but the old file is still in storage. Delete " +
        "it in the Supabase dashboard.");
      return;
    }
  }
  showMessage(constitutionMessage, "success", "Success: the constitution was saved.");
}

constitutionField.addEventListener("change", checkConstitutionFile);
setUpForm(constitutionForm, constitutionMessage, saveConstitution);
