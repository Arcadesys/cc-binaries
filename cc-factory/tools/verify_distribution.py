#!/usr/bin/env python3
"""Verify generated modules and the standalone installer in isolated CraftOS."""
import os
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parent
CRAFTOS = os.environ.get("CRAFTOS_BIN", "/Applications/CraftOS-PC.app/Contents/MacOS/craftos")


def main():
    bundle = (ROOT / "dist/factory.lua").read_text()
    modules = dict(re.findall(r'bundled_modules\["([^"]+)"\] = \[===\[\n(.*?)\n\]===\]', bundle, re.S))
    expected = {p.stem: p.read_text() for p in ROOT.glob("*.lua")
                if p.name in ("factory.lua", "turtle_os.lua", "fleet_coordinator.lua", "fleet_worker.lua") or p.name.startswith(("lib_", "state_"))}
    assert modules == expected, "Bundled modules differ from current source"
    with tempfile.TemporaryDirectory(prefix="mining-distribution-") as tmp:
        base = Path(tmp)
        results = base / "results"
        results.mkdir()
        code = r'''
local ok,err=pcall(function()
  local journal=assert(fs.open("/mining-install-preserve.checkpoint","w"));journal.write("preserve existing job");journal.close()
  assert(shell.run("/src/cc-factory/dist/factory.lua"), "Standalone installer failed")
  assert(shell.run("/src/cc-factory/dist/factory.lua"), "Repeated standalone installer failed")
  local preserved=assert(fs.open("/mining-install-preserve.checkpoint","r"));assert(preserved.readAll()=="preserve existing job","Installer changed job journal");preserved.close()
  for _,name in ipairs(fs.list("/src/cc-factory")) do
    if name=="factory.lua" or name=="turtle_os.lua" or name=="fleet_coordinator.lua" or name=="fleet_worker.lua" or name:match("^lib_.*%.lua$") or name:match("^state_.*%.lua$") then
      local a=assert(fs.open("/src/cc-factory/"..name,"r")); local expected=a.readAll();a.close()
      local b=assert(fs.open("/"..name,"r")); local installed=b.readAll();b.close()
      -- bundle.js adds one newline before the long-string closing delimiter.
      assert(installed==expected.."\n","Standalone content mismatch: "..name)
      assert(load(installed,"@"..name),"Invalid Lua: "..name)
    end
  end
end)
local f=assert(fs.open("/results/result.txt","w"));f.write(ok and "PASS installer, repeat install, preserved journal and source readback" or "FAIL "..tostring(err));f.close();os.shutdown()
'''
        proc = subprocess.run([CRAFTOS, "--headless", "--directory", str(base / "emulator"),
                               "--mount-ro", f"/src={REPO}", "--mount-rw", f"/results={results}",
                               "--exec", code], capture_output=True, timeout=60)
        result = results / "result.txt"
        assert proc.returncode == 0 and result.exists(), "Installer emulator failed"
        report = result.read_text()
        print(f"PASS {len(expected)} bundled modules match source")
        print(report)
        assert report.startswith("PASS"), report


if __name__ == "__main__":
    main()
