local h = require("tests.helpers")
local taint = require("semgrep.taint")

h.describe("taint.build_rule", function()
  h.it("returns YAML with mode taint", function()
    local rule = taint.build_rule("user_input()", "execute($X)", "python")
    h.ok(rule:find("mode: taint"), "should contain mode: taint")
  end)

  h.it("includes the source pattern", function()
    local rule = taint.build_rule("user_input()", "execute($X)", "python")
    h.ok(rule:find("user_input()", 1, true), "should contain source pattern")
  end)

  h.it("includes the sink pattern", function()
    local rule = taint.build_rule("user_input()", "execute($X)", "python")
    h.ok(rule:find("execute($X)", 1, true), "should contain sink pattern")
  end)

  h.it("includes pattern-sources and pattern-sinks sections", function()
    local rule = taint.build_rule("$SRC", "$SINK", "go")
    h.ok(rule:find("pattern%-sources:"), "should contain pattern-sources")
    h.ok(rule:find("pattern%-sinks:"), "should contain pattern-sinks")
  end)

  h.it("uses the specified language", function()
    local rule = taint.build_rule("$X", "$Y", "go")
    h.ok(rule:find("- go", 1, true), "should contain language go")
  end)

  h.it("includes rule id and severity", function()
    local rule = taint.build_rule("$X", "$Y", "python")
    h.ok(rule:find("id: semgrep%-nvim%-taint"), "should contain rule id")
    h.ok(rule:find("severity: WARNING"), "should contain severity")
  end)

  h.it("handles multiline source pattern", function()
    local rule = taint.build_rule("def $FN(...):\n    ...", "execute($X)", "python")
    h.ok(rule:find("def $FN(...):", 1, true), "should contain first line of source")
    h.ok(rule:find("    ...", 1, true), "should contain second line of source")
  end)

  h.it("handles multiline sink pattern", function()
    local rule = taint.build_rule("$X", "eval(\n  $EXPR\n)", "javascript")
    h.ok(rule:find("eval(", 1, true), "should contain first line of sink")
    h.ok(rule:find("  $EXPR", 1, true), "should contain second line of sink")
  end)
end)

h.describe("taint.build_cmd", function()
  h.it("builds correct argv with --config and --pro", function()
    local cmd = taint.build_cmd("/tmp/rule.yaml", "/home/project")
    h.eq({
      "semgrep", "scan", "--json", "--quiet",
      "--config", "/tmp/rule.yaml",
      "--pro",
      "/home/project",
    }, cmd)
  end)

  h.it("uses the configured cmd from config", function()
    local config = require("semgrep.config")
    local original = config.options.cmd
    config.options.cmd = "/custom/semgrep"
    local cmd = taint.build_cmd("/tmp/rule.yaml", ".")
    h.eq("/custom/semgrep", cmd[1])
    config.options.cmd = original
  end)

  h.it("does not include -e or -l flags", function()
    local cmd = taint.build_cmd("/tmp/rule.yaml", ".")
    for _, arg in ipairs(cmd) do
      h.neq("-e", arg, "should not contain -e")
      h.neq("-l", arg, "should not contain -l")
    end
  end)

  h.it("includes extra_args from config", function()
    local config = require("semgrep.config")
    local original = config.options.extra_args
    config.options.extra_args = { "--verbose" }
    local cmd = taint.build_cmd("/tmp/rule.yaml", ".")
    local found = false
    for _, arg in ipairs(cmd) do
      if arg == "--verbose" then
        found = true
      end
    end
    h.ok(found, "should include --verbose from extra_args")
    config.options.extra_args = original
  end)
end)

local taint_input = require("semgrep.taint_input")

h.describe("taint_input.validate_patterns", function()
  h.it("returns both patterns when both are non-empty", function()
    local source, sink, err = taint_input.validate_patterns({ "src()" }, { "sink()" })
    h.eq("src()", source)
    h.eq("sink()", sink)
    h.is_nil(err)
  end)

  h.it("returns error when source is empty", function()
    local source, sink, err = taint_input.validate_patterns({ "" }, { "sink()" })
    h.is_nil(source)
    h.is_nil(sink)
    h.ok(err, "should return an error message")
  end)

  h.it("returns error when sink is empty", function()
    local source, sink, err = taint_input.validate_patterns({ "src()" }, { "" })
    h.is_nil(source)
    h.is_nil(sink)
    h.ok(err, "should return an error message")
  end)

  h.it("returns error when both are empty", function()
    local source, sink, err = taint_input.validate_patterns({}, {})
    h.is_nil(source)
    h.is_nil(sink)
    h.ok(err, "should return an error message")
  end)

  h.it("strips trailing empty lines from both patterns", function()
    local source, sink, err = taint_input.validate_patterns(
      { "src()", "" },
      { "sink()", "", "" }
    )
    h.eq("src()", source)
    h.eq("sink()", sink)
    h.is_nil(err)
  end)
end)
