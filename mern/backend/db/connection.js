import fs from "fs";
import pg from "pg";

// DATABASE_URL looks like: postgres://user:password@host:5432/dbname
// (no "?sslmode=..." in it: SSL is set with DB_SSL below)
const connectionString =
  process.env.DATABASE_URL || "postgres://mern:mern@localhost:5432/mern";

// Amazon RDS requires SSL. DB_SSL=true turns it on and checks the server's
// certificate against the AWS RDS certificate bundle baked into the image.
const ssl =
  process.env.DB_SSL === "true"
    ? { ca: fs.readFileSync("/app/rds-ca.pem").toString() }
    : false;

// A pool keeps a few connections open and reuses them for each request
const pool = new pg.Pool({ connectionString, ssl, max: 10 });

// Create the table on startup if it doesn't exist yet.
// (Real projects use a migration tool for this; fine for learning.)
try {
  await pool.query(`
    CREATE TABLE IF NOT EXISTS records (
      id       SERIAL PRIMARY KEY,
      name     TEXT NOT NULL,
      position TEXT NOT NULL,
      level    TEXT NOT NULL
    )
  `);
  console.log("Connected to PostgreSQL, table 'records' is ready");
} catch (err) {
  console.error("Could not connect to PostgreSQL:", err.message);
}

export default pool;
