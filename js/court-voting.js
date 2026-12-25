// Shows if voting is open, and opens or closes it.

const openButton = document.querySelector("#open-button");
const closeButton = document.querySelector("#close-button");

function findEmptyTitles() {
  return titles.filter((courtTitle) =>
    !candidates.some((candidate) => candidate.title === courtTitle.title));
}

// A grade can only vote when both of its lists have a name.
function showEmptyLists() {
  const emptyTitles = findEmptyTitles();
  const names = emptyTitles.map((courtTitle) =>
    `${courtTitle.title} (grade ${courtTitle.grade})`);
  const box = document.querySelector("#empty-lists");
  box.hidden = names.length === 0;
  box.textContent = `Warning: nobody is on these lists: ${names.join(", ")}. ` +
    "A grade cannot vote until both of its lists have a name.";
}

function showVoting() {
  const status = document.querySelector("#voting-status");
  status.textContent = voting.is_open ? "open" : "closed";
  status.className = voting.is_open ? "label label-success" : "label";

  document.querySelector("#open-voting").hidden = !voting.is_open;
  document.querySelector("#voting-code").textContent = voting.voting_code;
  document.querySelector("#open-box").hidden = voting.is_open;
  document.querySelector("#close-box").hidden = !voting.is_open;
  showEmptyLists();
}

// "functionName" is the database function that opens or closes voting.
async function changeVoting(button, functionName, successText) {
  // Stops a second press while the first one is still working.
  button.disabled = true;
  const { error } = await database.rpc(functionName);
  button.disabled = false;

  if (error) {
    showMessage(courtMessage, "error", describeError(error));
    button.focus();
    return;
  }
  await showChanges(successText, "voting-title");
}

openButton.addEventListener("click", () =>
  changeVoting(openButton, "open_court_voting", "Success: voting is open."));
closeButton.addEventListener("click", () =>
  changeVoting(closeButton, "close_court_voting", "Success: voting is closed."));
