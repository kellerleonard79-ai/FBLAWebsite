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
    `${courtTitle.title} (${courtTitle.grade}th grade)`);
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

// js/confirm-dialog.js asks first, then calls showChanges in js/homecoming-court.js.
function askToOpenVoting() {
  askFirst({
    title: "Open voting?",
    text: "This makes a new voting code. Anyone who has the code can vote. Results stay " +
      "hidden until you close voting.",
    buttonText: "Open voting",
    action: () => database.rpc("open_court_voting"),
    successText: "Success: voting is open.",
    part: "voting-title",
  }, openButton);
}

function askToCloseVoting() {
  askFirst({
    title: "Close voting?",
    text: "Nobody can vote after this, and the results show to admins. If you open voting " +
      "again, the voting laptop needs the new code.",
    buttonText: "Close voting",
    action: () => database.rpc("close_court_voting"),
    successText: "Success: voting is closed.",
    part: "voting-title",
  }, closeButton);
}

openButton.addEventListener("click", askToOpenVoting);
closeButton.addEventListener("click", askToCloseVoting);
