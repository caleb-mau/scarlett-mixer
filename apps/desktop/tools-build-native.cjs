"use strict";
const {spawnSync} = require("node:child_process");
const path = require("node:path");
const root = path.resolve(__dirname, "../..");
const build = path.join(root, "build", "native-host");
const source = path.join(root, "NativeHost");
const stage = path.join(build, "stage");

function run(exe,args) {
  const result = spawnSync(exe,args,{stdio:"inherit",windowsHide:true});
  if (result.error) throw result.error;
  if (result.status !== 0) process.exit(result.status || 1);
}
run("cmake",["-S",source,"-B",build,"-DCMAKE_BUILD_TYPE=Release"]);
run("cmake",["--build",build,"--config","Release","--parallel"]);
run("ctest",["--test-dir",build,"-C","Release","--output-on-failure"]);
run("cmake",["--install",build,"--config","Release","--prefix",stage]);
console.log("MixSpan native host installed in "+stage);
