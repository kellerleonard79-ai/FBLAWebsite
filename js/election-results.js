// Shows the votes after voting closes, and confirms or undoes the winner of each race.
// Also shows the adviser who voted.

const resultsStatus = document.querySelector("#results-status");
const resultsTables = document.querySelector("#results-tables");

// ---------- Confirming a winner ----------

function askToConfirmWinner(race, result, button) {
  askFirst({
    title: "Confirm this winner?",
    text: `${result.full_name} becomes ${race.position} right away, and gets the role that ` +
      "comes with it. If someone else has this position now, their term ends, and their " +
      "unfinished tasks move to the winner.",
    buttonText: "Confirm winner",
    action: () => database.rpc("confirm_winner", { which_candidate: result.candidate_id }),
    successText: `Success: ${result.full_name} is the winner.`,
    part: "results",
  }, button);
}

function askToUndoWinner(race, result, button) {
  askFirst({
    title: "Undo this winner?",
    text: `${result.full_name} goes back to the position and role they had before. ` +
      `If someone else was ${race.position} before, they get it back.`,
    buttonText: "Undo winner",
    action: () => database.rpc("undo_winner", { which_race: race.id }),
    successText: "Success: the winner was undone.",
    part: "results",
  }, button);
}

// ---------- Showing the results ----------

// Only a candidate with the most votes can win. More than one means a tie.
function addResultButton(cell, race, result, mostVotes) {
  const winnerId = race.race_winners && race.race_winners.candidate_id;
  if (result.candidate_id === winnerId) {
    addButton(cell, "Undo", `${result.full_name} as the winner`,
      (button) => askToUndoWinner(race, result, button));
  } else if (result.votes === mostVotes) {
    addButton(cell, "Confirm", `${result.full_name} as the winner`,
      (button) => askToConfirmWinner(race, result, button));
  }
}

function makeResultRow(race, result, mostVotes) {
  const row = document.createElement("tr");
  const name = addText(row, "th", `${result.full_name} `);
  name.scope = "row";
  name.className = "wrap-cell";
  if (race.race_winners && race.race_winners.candidate_id === result.candidate_id) {
    addText(name, "span", "Winner").className = "label label-success";
  }

  addText(row, "td", result.votes).className = "number";
  const buttonCell = addText(row, "td", "");
  buttonCell.className = "screen-only";
  addResultButton(buttonCell, race, result, mostVotes);
  return row;
}

function makeResultTable(race, results) {
  const table = document.createElement("table");
  addText(table, "caption", race.position);
  const headings = addText(addText(table, "thead", ""), "tr", "");
  ["Candidate", "Votes", "Change"].forEach((text) => addText(headings, "th", text).scope = "col");
  headings.children[1].className = "number";
  headings.children[2].className = "screen-only";

  const mostVotes = results[0].votes;
  const rows = results.map((result) => makeResultRow(race, result, mostVotes));
  addText(table, "tbody", "").append(...rows);

  const box = document.createElement("div");
  box.className = "table-box";
  box.append(table);
  return box;
}

// "results" has the most votes first.
function addRaceResult(race, results) {
  const part = addText(resultsTables, "div", "");
  part.className = "space-large";

  if (isRunningIn(race)) {
    addText(part, "p", `${race.position}: you are running in this race, so another admin must ` +
      "count it.");
    return;
  }
  if (results.length === 0) {
    addText(part, "p", `${race.position}: nobody was on the ballot.`);
    return;
  }

  part.append(makeResultTable(race, results));
  const tied = results.filter((result) => result.votes === results[0].votes);
  if (tied.length > 1) {
    addText(part, "p", `This is a tie between ${tied.map((one) => one.full_name).join(" and ")}. ` +
      "An admin picks the winner.");
  }
}

async function loadResults(election) {
  resultsTables.replaceChildren();
  // The database refuses to give results early too.
  if (election.voting !== "Closed") {
    resultsStatus.textContent =
      "Results show after you close voting, so nobody can see how one member voted.";
    return;
  }

  const { data, error } = await database.rpc("election_results", { which_election: election.id });
  if (election !== shownElection) {
    return;
  }
  if (error) {
    resultsStatus.textContent =
      "Error: the results could not load. Check your internet and reload the page.";
    return;
  }

  resultsStatus.textContent = "The candidate with the most votes wins.";
  races.forEach((race) => addRaceResult(race, data.filter((one) => one.race_id === race.id)));
}

// ---------- Who voted, for the adviser only ----------

async function loadVoters(election) {
  if (!currentMember.permissions.includes("view_voter_list")) {
    return;
  }

  const count = document.querySelector("#voter-count");
  const list = document.querySelector("#voter-names");
  document.querySelector("#voters-section").hidden = false;

  const { data, error } = await database
    .rpc("election_voter_names", { which_election: election.id });
  if (election !== shownElection) {
    return;
  }
  list.replaceChildren();
  if (error) {
    count.textContent = "Error: the names could not load. Check your internet and reload the page.";
    return;
  }

  // The database sends null when nobody has voted.
  const names = data || [];
  count.textContent = `Members who voted: ${names.length}`;
  names.forEach((name) => addText(list, "li", name));
}
