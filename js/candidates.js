// Shows everyone who is running in the current election. Anyone can open this page.
//
// People typed these names, so this file only uses textContent for them, never
// innerHTML. That way typed code cannot run.

function makeRaceCard(position, rows) {
  const card = document.createElement("article");
  card.className = "card";
  addText(card, "h3", position);

  // A race with no approved candidates has one row with no name.
  if (rows[0].full_name === null) {
    addText(card, "p", "No candidates yet.");
    return card;
  }
  const list = addText(card, "ul", "");
  rows.forEach((row) => addText(list, "li", row.full_name));
  return card;
}

async function showCandidates() {
  const { data: rows, error } = await database.rpc("public_candidates");
  if (error) {
    showMessage(document.querySelector("#candidates-message"), "error",
      "Error: the candidates could not load. Check your internet and reload the page.");
    return;
  }
  if (rows.length === 0) {
    document.querySelector("#candidates-status").textContent = "There is no election right now.";
    return;
  }

  document.querySelector("#election-name").textContent = rows[0].election_name;
  // A Set keeps one of each position, in the order that the database sent.
  const positions = [...new Set(rows.map((row) => row.race_position))];
  document.querySelector("#candidate-list").replaceChildren(...positions.map((position) =>
    makeRaceCard(position, rows.filter((row) => row.race_position === position))));
  document.querySelector("#candidates-section").hidden = false;
}

showCandidates();
