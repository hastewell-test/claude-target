const { execSync } = require("node:child_process");
const prefix = `-${process.env.GITHUB_RUN_ID}-${process.env.GITHUB_RUN_ATTEMPT}-`;
const run = (command) => execSync(command, { encoding: "utf8" });
const containers = run("docker ps --all --format '{{.Names}} {{.Status}} {{.Labels}}'");
const networks = run("docker network ls --format '{{.Name}}'");
console.log("containers at the end:\n" + containers + "networks at the end:\n" + networks);
const left = (containers + networks).split("\n").filter((line) => line.includes(prefix));
if (left.length > 0) {
  console.log(`::error::left by this job: ${left.join(" | ")}`);
  process.exitCode = 1;
} else {
  console.log(`PASS: nothing with ${prefix} is left`);
}
