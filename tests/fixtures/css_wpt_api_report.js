setup({output: false, message_events: []});
add_completion_callback((tests, status) => {
    const results = tests.map(test => [test.name, test.status, test.message]);
    document.getElementById('wpt-result').textContent = JSON.stringify([status.status, status.message, results]);
});
