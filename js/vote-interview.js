// The form where a candidate books an interview time, or moves to a different one.

const interviewForm = document.querySelector("#interview-form");
const interviewMessage = document.querySelector("#interview-message");
const interviewField = document.querySelector("#interview-time");

function describeBooking() {
  if (application.interview_times) {
    return `Your interview is ${describeInterview(application.interview_times)}. To change it, ` +
      "book a different time.";
  }
  return "You have not booked an interview.";
}

async function showInterview() {
  // Someone who was not approved has no interview to book.
  if (!application || application.status === "Rejected") {
    document.querySelector("#interview-section").hidden = true;
    return;
  }

  document.querySelector("#interview-status").textContent = describeBooking();
  const { data: times, error } = await database
    .rpc("open_interview_times", { which_election: election.id });
  if (error) {
    interviewForm.hidden = true;
    showMessage(interviewMessage, "error",
      "Error: the interview times could not load. Check your internet and reload the page.");
    return;
  }

  interviewForm.hidden = times.length === 0;
  // js/forms.js leaves the button off after a save, but they can book again.
  interviewForm.querySelector("button").disabled = false;
  if (times.length === 0) {
    addText(document.querySelector("#interview-status"), "span", " No other times are open now.");
  }
  interviewField.replaceChildren(new Option("Choose one", ""));
  times.forEach((time) => interviewField.add(new Option(describeInterview(time), time.id)));
}

async function saveInterview() {
  const { error } = await database.rpc("book_interview", { which_time: interviewField.value });
  if (error) {
    showMessage(interviewMessage, "error", describeError(error));
    // Someone may have taken this time, so show the ones that are still open.
    await showInterview();
    return false;
  }

  await showChanges("Success: your interview is booked.", "interview");
  return true;
}

setUpForm(interviewForm, interviewMessage, saveInterview);
