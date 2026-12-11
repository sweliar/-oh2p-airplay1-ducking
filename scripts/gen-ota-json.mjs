#!/usr/bin/env node
import { createHash } from "node:crypto";

const model = (process.argv[2] || "OH2P").toUpperCase();
const version = process.argv[3] || "1.62.2";
const channel = process.argv[4] || "release";
const time = Date.now();
const sn = "";

const otaInfo = `channel=${channel}&filterID=${sn}&locale=zh_CN&model=${model}&time=${time}&version=${version}&8007236f-a2d6-4847-ac83-c49395ad6d65`;
const code = createHash("md5")
  .update(Buffer.from(otaInfo).toString("base64"))
  .digest("hex");

const payload = {
  sn,
  model,
  version,
  url: `http://api.miwifi.com/rs/grayupgrade/v2/${model}?model=${model}&version=${version}&channel=${channel}&filterID=${sn}&locale=zh_CN&time=${time}&s=${code}`,
};

console.log("# 复制下面整行（含外层单引号）粘贴到 GitHub Actions 的 OTA 输入框：");
console.log(`'${JSON.stringify(payload)}'`);
