// Fills in the names on the homecoming voting page.
//
// Admins typed the names, so this file only uses textContent and Option for them,
// never innerHTML. That way typed code cannot run.

// Every name a student could choose, from the database. A list with nobody on it
// has one row with no name.
let ballot = [];

const firstChoice = document.querySelector("#first-choice");
const secondChoice = document.querySelector("#second-choice");
const firstLabel = document.querySelector("#first-choice-label");
const secondLabel = document.querySelector("#second-choice-label");

function findRows(grade, listNumber) {
  return ballot.filter((row) => row.grade === grade && row.list_number === listNumber);
}

// True if both of the grade's lists have a name.
function canGradeVote(grade) {
  return findRows(grade, 1)[0].name !== null && findRows(grade, 2)[0].name !== null;
}

function fillList(select, label, rows) {
  label.textContent = rows[0].title;
  select.replaceChildren(new Option("Choose one", ""));
  rows.forEach((row) => select.add(new Option(row.name, row.name)));
}

function showGradeNames(grade) {
  fillList(firstChoice, firstLabel, findRows(grade, 1));
  fillList(secondChoice, secondLabel, findRows(grade, 2));
}

// Leaves nothing from the last student on the page, even where it is hidden.
function clearBallot() {
  firstChoice.replaceChildren();
  secondChoice.replaceChildren();
  document.querySelector("#review-list").replaceChildren();
}

function fillReview(vote) {
  const lines = [
    `Student number: ${vote.number_typed}`,
    `Grade: ${vote.voter_grade}`,
    `${firstLabel.textContent}: ${vote.first_choice}`,
    `${secondLabel.textContent}: ${vote.second_choice}`,
  ];
  document.querySelector("#review-list").replaceChildren(...lines.map(function (text) {
    const line = document.createElement("p");
    line.textContent = text;
    return line;
  }));
}
