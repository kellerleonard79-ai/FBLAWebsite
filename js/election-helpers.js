// Small jobs that the elections, candidates, and vote pages share.

// P0001 is the database's code for an error message that we wrote ourselves in
// 010_elections.sql.
function describeError(error) {
  return error.code === "P0001" ? `Error: ${startLowercase(error.message)}` : saveErrorText;
}

// ---------- Dates and times ----------

function describeInterview(time) {
  return `${formatDate(time.interview_date)}, ${formatTime(time.start_time)} to ` +
    formatTime(time.end_time);
}

function formatDeadline(deadline) {
  return new Date(deadline).toLocaleString("en-US", { dateStyle: "full", timeStyle: "short" });
}

// ---------- Application status ----------

const statusNames = {
  Submitted: "Waiting for review", Approved: "Approved", Rejected: "Not approved",
};
const statusStyles = {
  Submitted: "label", Approved: "label label-success", Rejected: "label label-error",
};

function addStatusLabel(parent, status) {
  addText(parent, "span", statusNames[status]).className = statusStyles[status];
}
