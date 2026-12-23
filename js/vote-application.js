// The form where a member applies for a position or changes their application.

const applicationForm = document.querySelector("#application-form");
const applicationMessage = document.querySelector("#application-message");
const raceField = document.querySelector("#application-race");
const applicationButton = document.querySelector("#application-button");
const endorsementField = document.querySelector("#application-file");

// The storage area has the same limit and types. Checking here saves a long upload.
const largestEndorsement = 10 * 1024 * 1024;
const endorsementTypes = ["application/pdf", "image/jpeg", "image/png"];

// ---------- Showing the application ----------

function findRace(raceId) {
  return races.find((race) => race.id === raceId);
}

function showApplicationStatus(isPastDeadline) {
  const status = document.querySelector("#application-status");
  if (application) {
    status.textContent = `You applied for ${findRace(application.race_id).position}. `;
    addStatusLabel(status, application.status);
  } else if (isPastDeadline) {
    status.textContent = "The filing deadline has passed, so you cannot apply.";
  } else if (races.length === 0) {
    status.textContent = "There are no positions to apply for yet.";
  } else {
    status.textContent = "You have not applied. You can run for one position.";
  }
}

function showRaceChoices() {
  const changesLeft = application
    ? election.changes_allowed - application.changes_used
    : election.changes_allowed;
  raceField.replaceChildren(new Option("Choose one", ""));
  races.forEach((race) => raceField.add(new Option(race.position, race.id)));
  raceField.value = application ? application.race_id : "";
  raceField.disabled = application !== null && changesLeft <= 0;
  document.querySelector("#application-race-hint").textContent =
    `Times you can change your position after you apply: ${Math.max(changesLeft, 0)}`;
}

function showApplication() {
  const isPastDeadline = new Date() >= new Date(election.filing_deadline);
  const isRejected = application !== null && application.status === "Rejected";
  showApplicationStatus(isPastDeadline);
  applicationForm.hidden = isPastDeadline || isRejected || races.length === 0;

  resetForm(applicationForm, applicationMessage);
  showRaceChoices();
  document.querySelector("#application-rules").textContent = election.rules;
  endorsementField.required = application === null;
  document.querySelector("#application-file-label").textContent = application
    ? "New endorsement (leave empty to keep the one you sent)"
    : "Endorsement";
  applicationButton.textContent =
    application ? "Save changes and send again" : "Send application";
  // js/forms.js leaves the button off after a save, but they can send it again.
  applicationButton.disabled = false;
}

// ---------- Saving ----------

function checkEndorsement() {
  const file = endorsementField.files[0];
  const isWrong = file &&
    (file.size > largestEndorsement || !endorsementTypes.includes(file.type));
  // Any text here makes the browser count the field as wrong.
  endorsementField.setCustomValidity(isWrong ? "wrong file" : "");
}

function makeEndorsementPath(file) {
  // Storage refuses some symbols and very long names. The random id keeps two files
  // with the same name apart.
  const safeName = file.name.replace(/[^\w.-]/g, "_").slice(-100);
  return `${currentMember.id}/${crypto.randomUUID()}-${safeName}`;
}

async function saveApplication() {
  const files = database.storage.from("endorsements");
  const oldPath = application && application.endorsement_path;
  const newFile = endorsementField.files[0];
  const path = newFile ? makeEndorsementPath(newFile) : oldPath;

  if (newFile) {
    showMessage(applicationMessage, "info", "Uploading the file. This may take a minute.");
    const { error } = await files.upload(path, newFile);
    if (error) {
      showMessage(applicationMessage, "error", saveErrorText);
      return false;
    }
  }

  const { error } = await database.rpc("save_application", {
    which_race: raceField.value, endorsement: path, accepts_rules: true,
  });
  if (error) {
    // Do not leave behind a file that no application uses.
    if (newFile) {
      await files.remove([path]);
    }
    showMessage(applicationMessage, "error", describeError(error));
    return false;
  }

  // Only this member can open the old file now, so it does no harm if this fails.
  if (newFile && oldPath) {
    await files.remove([oldPath]);
  }
  await showChanges("Success: your application was sent. An admin will review it.", "application");
  return true;
}

endorsementField.addEventListener("change", checkEndorsement);
setUpForm(applicationForm, applicationMessage, saveApplication);
