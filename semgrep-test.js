const { exec } = require("child_process");
const express = require("express");

const app = express();

app.get("/run", (req, res) => {
  exec(req.query.command, (error, stdout) => {
    res.send(stdout);
  });
});