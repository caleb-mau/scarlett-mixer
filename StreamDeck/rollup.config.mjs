import { nodeResolve } from "@rollup/plugin-node-resolve";
import typescript from "@rollup/plugin-typescript";
import commonjs from "@rollup/plugin-commonjs";
export default {
  input: "src/plugin.ts",
  output: { file: "com.calebmau.scarlettmixer.sdPlugin/bin/plugin.js", format: "es" },
  plugins: [
    nodeResolve({ preferBuiltins: true }),
    commonjs(),
    typescript({ tsconfig: "tsconfig.json" })
  ]
};
