const apiUrl = "https://YOUR_API_ID.execute-api.ap-south-1.amazonaws.com/prod/subscribe";

async function subscribe() {
    const email = document.getElementById('email').value;
    const topic = document.getElementById('topic').value;

    if (!email || !topic) {
        alert("Please enter both email and mood.");
        return;
    }

    try {
        const response = await fetch(apiUrl, {
            method: 'POST',
            headers: {'Content-Type': 'application/json'},
            body: JSON.stringify({email, topic})
        });

        const data = await response.json();
        document.getElementById('response').innerText = data.message || "Notification sent!";
        document.getElementById('subscribeForm').reset();

    } catch (error) {
        console.error(error);
        document.getElementById('response').innerText = "Something went wrong. Try again!";
    }
}
