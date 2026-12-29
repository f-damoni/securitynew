// Tiny example web server. It exists only to show the SBOM: it uses one package, express.
const express = require("express");

const app = express();

app.get("/", (request, response) => {
  response.send("Hello from Node.js");
});

app.listen(3000, () => console.log("Open http://localhost:3000"));

// Test only, not a real key.
const apiKey = "fake-key-for-test-1";
