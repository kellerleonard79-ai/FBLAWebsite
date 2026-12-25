// Shows the tables on the members page, and filters the list of members.

const filterForm = document.querySelector("#filter-form");

// ---------- Filters ----------

function showPositionChoices() {
  const select = filterForm.elements["filter-position"];
  const chosen = select.value;
  const positions = members.map((member) => member.position).filter((position) => position);

  // Removes every choice except the first one, which is "All". Set removes the
  // positions that repeat.
  select.length = 1;
  [...new Set(positions)].sort().forEach((name) => select.add(new Option(name, name)));

  // Keep what was chosen, unless nobody has that position anymore.
  select.value = chosen;
  if (select.selectedIndex === -1) {
    select.selectedIndex = 0;
  }
}

function findMembers() {
  const search = filterForm.elements["filter-name"].value.trim().toLowerCase();
  const grade = filterForm.elements["filter-grade"].value;
  const position = filterForm.elements["filter-position"].value;
  // Only admins get members who are not active, so only they see this filter.
  const status = isAdmin() ? filterForm.elements["filter-status"].value : "";

  return members.filter((member) =>
    member.full_name.toLowerCase().includes(search) &&
    (grade === "" || member.grade === Number(grade)) &&
    (position === "" || member.position === position) &&
    (status === "" || member.status === status));
}

// ---------- Tables ----------

// The name is the heading of its row, so screen readers say it with each cell.
function addNameCell(row, member) {
  const cell = document.createElement("th");
  cell.scope = "row";
  if (isAdmin()) {
    const link = document.createElement("a");
    link.href = `/pages/profile.html?member=${member.id}`;
    link.textContent = member.full_name;
    cell.append(link);
  } else {
    cell.textContent = member.full_name;
  }
  row.append(cell);
}

function makeMemberRow(member) {
  const row = document.createElement("tr");
  addNameCell(row, member);
  addText(row, "td", member.grade || "None");
  addText(row, "td", member.position || "None");
  if (isAdmin()) {
    addText(row, "td", member.role);
    addText(row, "td", member.student_number);
    addText(row, "td", member.dues_paid ? "Paid" : "Not paid");
    addText(row, "td", statusNames[member.status]);
  }
  return row;
}

function makeWaitingRow(member) {
  const row = document.createElement("tr");
  addNameCell(row, member);
  addText(row, "td", member.student_number);
  addText(row, "td", member.grade || "None");
  addText(row, "td", member.email);

  const buttonCell = addText(row, "td", "");
  buttonCell.className = "screen-only";
  const buttons = addText(buttonCell, "div", "");
  buttons.className = "button-row";
  addButton(buttons, "Approve", member.full_name, (button) => openApproveForm(member, button));
  addButton(buttons, "Reject", member.full_name, (button) => askToRejectSignUp(member, button));
  return row;
}

function showMembers() {
  const found = findMembers();
  document.querySelector("#member-rows").replaceChildren(...found.map(makeMemberRow));
  document.querySelector("#member-count").textContent =
    describeCount(found.length, members.length, "members");
}

// General members never get pending members, so they never see this table.
function showWaiting() {
  const waiting = members.filter((member) => member.status === "pending");
  document.querySelector("#waiting-rows").replaceChildren(...waiting.map(makeWaitingRow));
  document.querySelector("#waiting").hidden = waiting.length === 0;
}

filterForm.addEventListener("input", showMembers);
// The list already changes while typing, so Enter should not reload the page.
filterForm.addEventListener("submit", (event) => event.preventDefault());
