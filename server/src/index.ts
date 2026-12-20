import { createWalkieServer } from "./server.js";

const walkie = createWalkieServer();
const port = await walkie.listen();
console.log(`Quick Walkie Talkie server listening on http://${walkie.config.host}:${port}`);
console.log(`Privacy: /privacy   Support: /support   Health: /health`);
if (walkie.config.devOtp) {
  console.log("Dev OTP mode is on: verification codes are logged and returned as devCode.");
}
