// The part of the task form that picks people: one at a time, by committee, or by
// grade. Nothing is saved until the officer presses "Save task".

const peoplePicker = document.querySelector("#task-people");
const peopleStatus = document.querySelector("#people-status");
const pickedList = document.querySelector("#picked-list");

// Everyone who can be put on a task, and the committees with their members.
let allPeople = [];
let committees = [];

// The people picked so far, in ABC order.
let pickedPeople = [];

// ---------- Loading the choices ----------

// Such as "Casey Class, Junior Class President, grade 11". Many members have no
// position, and the adviser has no grade.
function describePerson(person) {
  const parts = [person.full_name];
  if (person.member_position) {
    parts.push(person.member_position);
  }
  if (person.grade) {
    parts.push(`grade ${person.grade}`);
  }
  return parts.join(", ");
}

function makeChoiceGroup(label, choices) {
  const group = document.createElement("optgroup");
  group.label = label;
  group.append(...choices);
  return group;
}

// The values look like "grade:9", so the page can tell the three kinds apart.
function showPeopleChoices() {
  peoplePicker.replaceChildren(
    new Option("Choose", ""),
    makeChoiceGroup("Everyone on a committee",
      committees.map((one) => new Option(one.name, `committee:${one.id}`))),
    makeChoiceGroup("Everyone in a grade",
      [9, 10, 11, 12].map((grade) => new Option(`Grade ${grade}`, `grade:${grade}`))),
    makeChoiceGroup("One person",
      allPeople.map((person) => new Option(describePerson(person), `person:${person.member_id}`))),
  );
}

// Returns true if it worked.
async function loadPeopleChoices() {
  const [peopleRows, committeeRows] = await Promise.all([
    database.rpc("people_for_tasks"),
    // The part after "!" is needed because these tables are linked twice: once for
    // the members and once for the chair.
    database
      .from("committees")
      .select("id, name, committee_members!committee_members_committee_id_fkey(member_id)")
      .order("name"),
  ]);
  if (peopleRows.error || committeeRows.error) {
    return false;
  }

  allPeople = peopleRows.data;
  committees = committeeRows.data;
  showPeopleChoices();
  return true;
}

// ---------- Picking people ----------

// Turns a choice such as "grade:9" into a list of people.
function findPeople(choice) {
  const [kind, id] = choice.split(":");
  if (kind === "grade") {
    return allPeople.filter((person) => person.grade === Number(id));
  }
  if (kind === "committee") {
    const committee = committees.find((one) => one.id === id);
    const memberIds = committee.committee_members.map((row) => row.member_id);
    return allPeople.filter((person) => memberIds.includes(person.member_id));
  }
  return allPeople.filter((person) => person.member_id === id);
}

// js/forms.js shows this error when the officer saves. Any text in
// setCustomValidity makes the browser count the field as wrong.
function checkPeople() {
  if (peoplePicker.value !== "") {
    peoplePicker.dataset.error = "press Add people, or change this back to \"Choose\".";
    peoplePicker.setCustomValidity("not added");
  } else if (pickedPeople.length === 0) {
    peoplePicker.dataset.error = "add at least one person.";
    peoplePicker.setCustomValidity("nobody");
  } else {
    peoplePicker.setCustomValidity("");
  }
}

function makePickedRow(person) {
  const row = document.createElement("li");
  row.style.marginBottom = "0.5rem";
  row.append(`${describePerson(person)} `);
  addButton(row, "Remove", person.full_name, () => removePerson(person));
  return row;
}

function showPicked(text) {
  pickedList.replaceChildren(...pickedPeople.map(makePickedRow));
  peopleStatus.textContent = `${text} People on this task: ${pickedPeople.length}.`.trim();
  checkPeople();
}

function addPeople() {
  if (peoplePicker.value === "") {
    peopleStatus.textContent = "Choose a committee, a grade, or a person first.";
    peoplePicker.focus();
    return;
  }

  const newPeople = findPeople(peoplePicker.value)
    .filter((person) => !pickedPeople.includes(person));
  // allPeople is in ABC order, so filtering it keeps that order.
  pickedPeople = allPeople.filter((person) =>
    pickedPeople.includes(person) || newPeople.includes(person));
  peoplePicker.value = "";
  // Clear the error left from trying to save with nobody picked.
  peoplePicker.removeAttribute("aria-invalid");
  document.querySelector("#task-people-error").textContent = "";
  showPicked(`Added: ${newPeople.length}.`);
}

function removePerson(person) {
  const place = pickedPeople.indexOf(person);
  pickedPeople = pickedPeople.filter((one) => one !== person);
  showPicked(`Removed ${person.full_name}.`);

  // The button that was pressed is gone, so move keyboard focus to the next one.
  const buttons = pickedList.querySelectorAll("button");
  (buttons[place] || buttons[place - 1] || peoplePicker).focus();
}

// Starts the form with the people who are already on the task.
function preparePeople(task) {
  const memberIds = task ? task.roster.map((person) => person.member_id) : [];
  pickedPeople = allPeople.filter((person) => memberIds.includes(person.member_id));
  showPicked("");
}

peoplePicker.addEventListener("change", checkPeople);
document.querySelector("#add-people-button").addEventListener("click", addPeople);
