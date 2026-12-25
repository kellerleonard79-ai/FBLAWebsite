// Shows the results of each grade, clears the votes, and shows the adviser which numbers
// voted.

const resultsStatus = document.querySelector("#results-status");
const resultsTables = document.querySelector("#results-tables");

// ---------- Results ----------

function addResultRow(tableBody, result) {
  const row = addText(tableBody, "tr", "");
  addText(row, "td", result.title);

  // Lets a long name wrap, so the table does not get very wide.
  const name = addText(row, "td", result.name);
  name.style.whiteSpace = "normal";
  name.style.overflowWrap = "anywhere";

  addText(row, "td", result.votes).className = "number";
}

function addHeadings(table) {
  const row = addText(addText(table, "thead", ""), "tr", "");
  ["Title", "Name", "Votes"].forEach(function (text) {
    addText(row, "th", text).scope = "col";
  });
  row.lastChild.className = "number";
}

function makeGradeTable(grade, results) {
  const table = document.createElement("table");
  addText(table, "caption", `Grade ${grade}`);
  addHeadings(table);

  const tableBody = addText(table, "tbody", "");
  titles.filter((courtTitle) => courtTitle.grade === grade).forEach(function (courtTitle) {
    results
      .filter((result) => result.title === courtTitle.title)
      .sort((a, b) => b.votes - a.votes || a.name.localeCompare(b.name))
      .forEach((result) => addResultRow(tableBody, result));
  });

  const box = document.createElement("div");
  box.className = "table-box";
  box.style.marginBottom = "1.5rem";
  box.append(table);
  return box;
}

async function loadResults() {
  resultsTables.replaceChildren();
  document.querySelector("#clear-box").hidden = true;

  // The database refuses to give results early too.
  if (voting.is_open) {
    resultsStatus.textContent =
      "Results show after you close voting, so nobody can see how one student voted.";
    return;
  }

  const { data: results, error } = await database.rpc("court_results");
  if (error) {
    resultsStatus.textContent =
      "Error: the results could not load. Check your internet and reload the page.";
    return;
  }

  const hasVotes = results.some((result) => result.votes > 0);
  resultsStatus.textContent = hasVotes ? "Most votes first." : "Nobody has voted yet.";
  document.querySelector("#clear-box").hidden = !hasVotes;
  if (hasVotes) {
    resultsTables.replaceChildren(
      ...[9, 10, 11, 12].map((grade) => makeGradeTable(grade, results)));
  }
}

// ---------- Clearing the votes ----------

const clearButton = document.querySelector("#clear-button");

function askToClearVotes() {
  askFirst({
    title: "Clear all votes?",
    text: "This erases the votes from every grade, and every student number can vote again. " +
      "Only do this after a test. You cannot undo it.",
    buttonText: "Clear all votes",
    action: () => database.rpc("clear_court_votes"),
    successText: "Success: all votes were cleared.",
    // The message is at the top of the page, close to this heading.
    part: "voting-title",
  }, clearButton);
}

clearButton.addEventListener("click", askToClearVotes);

// ---------- Numbers that voted ----------

async function loadVoters() {
  if (!currentMember.permissions.includes("view_voter_list")) {
    return;
  }

  const count = document.querySelector("#voter-count");
  const list = document.querySelector("#voter-numbers");
  document.querySelector("#voters-section").hidden = false;

  const { data, error } = await database.rpc("court_numbers_that_voted");
  list.hidden = true;
  if (error) {
    count.textContent = "Error: the numbers could not load. Check your internet and reload the page.";
    return;
  }

  // The database sends null when nobody has voted.
  const numbers = data || [];
  count.textContent = `Students who voted: ${numbers.length}`;
  list.hidden = numbers.length === 0;
  list.textContent = numbers.join(", ");
}
