import express from "express";

// The PostgreSQL connection pool
import db from "../db/connection.js";

// router is an instance of the express router.
// It handles every request that starts with /record.
const router = express.Router();

// The frontend expects each record's id in a field called "_id"
// (left over from MongoDB), so every SELECT renames id -> _id.
const COLUMNS = `id AS "_id", name, position, level`;

// Turn "/record/:id" into a number; null if it isn't a valid id
function parseId(value) {
  const id = Number(value);
  return Number.isInteger(id) && id > 0 ? id : null;
}

// Get all records
router.get("/", async (req, res) => {
  try {
    const result = await db.query(`SELECT ${COLUMNS} FROM records ORDER BY id`);
    res.status(200).send(result.rows);
  } catch (err) {
    console.error(err);
    res.status(500).send("Error fetching records");
  }
});

// Get one record by id
router.get("/:id", async (req, res) => {
  const id = parseId(req.params.id);
  if (!id) return res.status(404).send("Not found");
  try {
    // $1 is a placeholder: pg sends the value separately, so it can't inject SQL
    const result = await db.query(`SELECT ${COLUMNS} FROM records WHERE id = $1`, [id]);
    if (result.rows.length === 0) res.status(404).send("Not found");
    else res.status(200).send(result.rows[0]);
  } catch (err) {
    console.error(err);
    res.status(500).send("Error fetching record");
  }
});

// Create a record
router.post("/", async (req, res) => {
  try {
    const { name, position, level } = req.body;
    const result = await db.query(
      `INSERT INTO records (name, position, level) VALUES ($1, $2, $3) RETURNING ${COLUMNS}`,
      [name, position, level]
    );
    res.status(201).send(result.rows[0]);
  } catch (err) {
    console.error(err);
    res.status(500).send("Error adding record");
  }
});

// Update a record by id
router.patch("/:id", async (req, res) => {
  const id = parseId(req.params.id);
  if (!id) return res.status(404).send("Not found");
  try {
    const { name, position, level } = req.body;
    const result = await db.query(
      `UPDATE records SET name = $1, position = $2, level = $3 WHERE id = $4 RETURNING ${COLUMNS}`,
      [name, position, level, id]
    );
    if (result.rows.length === 0) res.status(404).send("Not found");
    else res.status(200).send(result.rows[0]);
  } catch (err) {
    console.error(err);
    res.status(500).send("Error updating record");
  }
});

// Delete a record by id
router.delete("/:id", async (req, res) => {
  const id = parseId(req.params.id);
  if (!id) return res.status(404).send("Not found");
  try {
    const result = await db.query(`DELETE FROM records WHERE id = $1`, [id]);
    res.status(200).send({ deleted: result.rowCount });
  } catch (err) {
    console.error(err);
    res.status(500).send("Error deleting record");
  }
});

export default router;
