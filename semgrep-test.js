const express = require("express");

const app = express();

app.get("/user", (req, res) => {
  const query = "SELECT * FROM users WHERE name = '" + req.query.name + "'";
  res.send(query);
});