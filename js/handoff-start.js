// The form where an admin starts a handoff by giving someone a position. It saves the
// same way that the profile page does, and the database does the rest.
// js/election-confirm.js has the pop-up that asks first.

const startForm = document.querySelector("#start-form");
const startMessage = document.querySelector("#start-message");
const startPosition = document.querySelector("#start-position");
const startMember = document.querySelector("#start-member");

// Everyone who is active, to find who has the position now.
let activeMembers = [];

// ---------- Filling in the form ----------

// The database refuses changes to the adviser, and to the admin's own position.
function canGetPosition(member) {
  return !member.is_adviser && member.id !== currentMember.id;
}

function describeMember(member) {
  const grade = member.grade ? `, ${member.grade}th grade` : "";
  const position = member.position ? `, ${member.position}` : "";
  return `${member.full_name}${grade}${position}`;
}

async function loadStartChoices() {
  const [positions, members] = await Promise.all([
    database.from("positions").select("title").order("group_name").order("sort_order"),
    database.from("members").select("id, full_name, grade, position, is_adviser")
      .eq("status", "active").order("full_name"),
  ]);
  if (positions.error || members.error) {
    showLoadError();
    return;
  }

  activeMembers = members.data;
  // Keeps only the first choice, which asks them to choose.
  startPosition.length = 1;
  startMember.length = 1;
  positions.data.forEach((position) => startPosition.add(new Option(position.title)));
  activeMembers.filter(canGetPosition).forEach((member) =>
    startMember.add(new Option(describeMember(member), member.id)));
}

// ---------- Asking and saving ----------

// js/election-confirm.js uses this to show why a save did not work.
function describeError(error) {
  return error.message;
}

// js/member-actions.js has saveMember, which returns an error message or an empty string.
async function givePosition(member, position) {
  const errorText = await saveMember(member.id, { position });
  return { error: errorText ? new Error(errorText) : null };
}

function describeChange(member, position) {
  const lines = [`${member.full_name} becomes ${position} right away.`];
  if (member.position) {
    lines.push(`They will not be ${member.position} anymore.`);
  }
  const oldOfficer = activeMembers.find((one) => one.position === position);
  if (oldOfficer) {
    lines.push(`${oldOfficer.full_name}'s term ends, and their unfinished tasks move to ` +
      `${member.full_name}.`);
  }
  return lines.join(" ");
}

function askToStart() {
  const position = startPosition.value;
  const member = activeMembers.find((one) => one.id === startMember.value);
  if (member.position === position) {
    showMessage(startMessage, "error",
      `Error: ${member.full_name} already is ${position}. Choose someone else.`);
    return false;
  }

  askFirst({
    title: "Start this handoff?",
    text: describeChange(member, position),
    buttonText: "Start handoff",
    action: () => givePosition(member, position),
    successText: `Success: ${member.full_name} is now ${position}.`,
  }, startForm.querySelector("button"));
  return false;
}

setUpForm(startForm, startMessage, askToStart);
