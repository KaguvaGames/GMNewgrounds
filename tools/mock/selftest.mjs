// Checks the pretend gateway itself with Node's own encryption:   node tools/mock/selftest.mjs
import { startMock, sealSecure, MOCK_APP_ID, mockState } from "./ngio_mock.mjs";
const srv = await startMock({ port: 0, quiet: true });
const url = `http://127.0.0.1:${srv.address().port}/gateway_v3.php`;
let pass = 0, fail = 0;
const ok = (c, w) => { c ? pass++ : fail++; console.log((c ? "ok   " : "FAIL ") + w); };
const call = async (req, form = true) => (await fetch(url, form ? { method: "POST", body: new URLSearchParams({ request: JSON.stringify(req) }) } : { method: "POST", body: JSON.stringify(req) })).json();
let r = await call({ app_id: MOCK_APP_ID, execute: { component: "Gateway.ping" } });
ok(r.success && r.result.data.pong === "pong", "ping");
r = await call({ app_id: "nope", execute: { component: "Gateway.ping" } });
ok(!r.success && r.error.code === 200, "wrong app id");
r = await call({ app_id: MOCK_APP_ID, execute: [{ component: "App.startSession" }] }, false);
const sid = r.result[0].data.session.id;
ok(sid && r.result[0].data.session.passport_url, "session (raw JSON body)");
await fetch(r.result[0].data.session.passport_url);
r = await call({ app_id: MOCK_APP_ID, session_id: sid, execute: [{ component: "App.checkSession" }, { component: "Medal.unlock", parameters: { id: 101 } }] });
ok(r.result[0].data.session.user?.name === "KaguvaTester", "signed in through the pretend Passport");
ok(r.result[1].data.error?.code === 201, "plain Medal.unlock refused");
for (const [cipher, encoder] of [["aes", "base64"], ["aes", "hex"], ["rc4", "base64"], ["rc4", "hex"]]) {
  Object.assign(mockState().config, { cipher, encoder });
  r = await call({ app_id: MOCK_APP_ID, session_id: sid, execute: [{ secure: sealSecure({ component: "Medal.unlock", parameters: { id: 103 } }) }] });
  ok(r.result[0].data.success && r.result[0].data.medal.unlocked, `secure Medal.unlock ${cipher}/${encoder}`);
}
r = await call({ app_id: MOCK_APP_ID, execute: Array.from({ length: 11 }, () => ({ component: "Gateway.ping" })) });
ok(!r.success && r.error.code === 107, "11 calls refused");
console.log(`RESULT=${fail ? "FAIL" : "PASS"} passed ${pass} failed ${fail}`);
srv.close(); process.exit(fail ? 1 : 0);
