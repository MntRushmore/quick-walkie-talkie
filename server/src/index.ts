import { mkdirSync } from "node:fs";
import { dirname } from "node:path";
import { loadConfig } from "./config.js";
import { createWalkieServer } from "./server.js";

const config = loadConfig();
mkdirSync(dirname(config.dbPath), { recursive: true });
mkdirSync(config.clipsDir, { recursive: true });

const walkie = createWalkieServer(config);
const port = await walkie.listen();
console.log(`Quick Walkie Talkie server listening on http://${walkie.config.host}:${port}`);
console.log(`Privacy: /privacy   Support: /support   Health: /health`);
if (walkie.config.devOtp) {
  console.log("Dev OTP mode is on: verification codes are logged and returned as devCode.");
}
