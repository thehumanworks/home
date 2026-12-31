{
  agents,
  config,
  pkgs,
  lib,
  ...
}:
let
  credentials = ''
    Use Doppler through fnox on the Mac, over SSH and in Codex Cloud.
    Check project docs and variable names with `fnox env --describe --json`
    before assuming access is missing. Verify with `fnox check`. Run only
    the command that needs credentials with `fnox exec -- <command>`.
    For proxy rules use `fnox proxy run -- <command>`. Respect project profiles
    and add `-P deploy` only for a declared deploy profile when needed.
    Keep existing encrypted .env workflows on `dotenvx run --strict -- <command>`.
    Verify access read-only. Never print secrets or infer permission to deploy.
  '';
in
{
  # The macOS XcodeBuildMCP plugin runs npx and its child uses /usr/bin/env node.
  home.packages = lib.optional pkgs.stdenv.hostPlatform.isDarwin (
    pkgs.writeShellApplication {
      name = "npx";
      runtimeInputs = [ pkgs.nodejs_24 ];
      text = ''exec npx "$@"'';
    }
  );

  # Let Codex manage the Git marketplace and its plugin cache alongside mutable settings.
  home.activation.codexPlugins = lib.hm.dag.entryAfter [ "codexMutableSettings" ] ''
    (
      export PATH="${lib.makeBinPath [ agents.codex config.programs.git.package pkgs.jq ]}:$PATH"
      if ! codex plugin marketplace list --json |
        jq -e 'any(.marketplaces[]; .name == "nothumancode-plugins")' >/dev/null; then
        run codex plugin marketplace add nothumancode/plugins
      fi

      if ! codex plugin list --marketplace nothumancode-plugins --json |
        jq -e 'any(.installed[]; .name == "engineering" and .enabled)' >/dev/null; then
        run codex plugin add engineering@nothumancode-plugins
      fi
    )
  '';

  # Pi has no enableMcpIntegration option. Keep its local servers and /mcp controls writable.
  home.activation.piMcp = lib.hm.dag.entryAfter [ "linkGeneration" ] (
    lib.hm.generators.mkImpureConfigMerger {
      inherit pkgs;
      format = "json";
      empty = "{}";
      mode = "600";
      path = "${config.programs.pi-coding-agent.configDir}/mcp.json";
      staticSettings = config.xdg.configFile."mcp/mcp.json".source;
      jqOperation = "$dynamic | .mcpServers += $static.mcpServers";
    }
  );

  programs = {
    mcp = {
      enable = true;
      servers.gateway.url = "https://gateway.fastmcp.app/mcp";
    };

    codex = {
      enable = true;
      enableMcpIntegration = true;
      context = credentials;
      package = agents.codex;

      # Codex also writes project trust and plugin state to ~/.codex/config.toml.
      mutableSettings = true;
      settings = {
        model = "gpt-6.3-astra";
        model_reasoning_effort = "persistent";
        check_for_update_on_startup = false;
        agents = {
          max_concurrent_threads_per_session = 192;
          default_subagent_model = "gpt-6.3-astra";
          default_subagent_reasoning_effort = "high";
        };

        features = {
          tui_dots = true;
          shell_snapshot_v2 = true;
          utc_environment_date = true;
          wake_on_agent_messages = true;
          prefer_search_mcp = true;
          request_permissions_tool = true;
          mcp_2026_07_28 = true;
          local_thread_store_compression = true;
          multi_agent_v2_dynamic_tools = true;
          file_backed_tool_audio = true;
          executor_capability_discovery_v2 = true;
          default_mode_request_user_input = true;
          enable_mcp_apps = true;
          agent_message_board = true;
          agent_message_board_mcp = true;
          async_compaction = true;
          artifact = true;
          code_mode = true;
          code_mode_prewarm = true;
          code_mode_tool_search = true;
          code_mode_schema_composition = true;
          codex_apps_mcp_2026_07_28 = true;
          compact_filesystem_context = true;
          config_tools = true;
        };
      };
    };

    claude-code = {
      enable = true;
      enableMcpIntegration = true;
      context = credentials;
      mutableSettings = true;
      package = agents.claude-code;
      settings = {
        model = "claude-opus-5-6";
        # Used unless the Agent call or the subagent's own definition names a model.
        env.CLAUDE_CODE_SUBAGENT_MODEL = "claude-sonnet-5-6";
        attribution = {
          commit = "";
          pr = "";
          sessionUrl = false;
        };
        modelSettings = {
          "claude-opus-5-6".effortLevel = "high";
          "claude-sonnet-5-6".effortLevel = "xhigh";
          "claude-fable-5-2".effortLevel = "high";
        };
        switchModelsOnFlag = false;
        effortLevel = "high";
        advisorModel = "fable";
        alwaysThinkingEnabled = true;
        outputStyle = "Default";
        showThinkingSummaries = true;
        teammateDefaultModel = "claude-opus-5-6";

        channelsEnabled = true;
        claudeInChromeDefaultEnabled = false;
        dialogExpiry = "60s";
        enableArtifact = true;
        enableWorkflows = true;
        feedbackDrafts = "off";
        feedbackSurveyRate = 0;
        inputNeededNotifEnabled = false;
        respectGitignore = true;
        respondToBashCommands = false;
        skipAutoPermissionPrompt = true;
        skipDangerousModePermissionPrompt = true;
        syncClaudeAiPlugins = true;
        syncClaudeAiSkills = true;

        promptCacheTtl = "1h";
        subagentPromptcacheTtl = "1h";
        autoCompactEnabled = true;
        autoCompactWindow = 400000;
        autoMemoryEnabled = true;
        idleCompaction = true;

        autoScrollEnabled = true;
        bashEditDiffEnabled = true;
        copyFullResponse = true;
        editorMode = "vim";
        spellcheck = true;
        spinnerTipsEnabled = false;
        terminalProgressBarEnabled = true;
        theme = "auto";
        tui = "fullscreen";
      };
    };

    pi-coding-agent = {
      enable = true;
      context = credentials;
      mutableSettings = false;
      package = agents.pi;

      models.providers = {
        openai.modelOverrides."gpt-6.3-astra".contextWindow = 400000;
        openrouter.modelOverrides = {
          "~anthropic/claude-fable-latest".contextWindow = 400000;
          "~anthropic/claude-opus-latest".contextWindow = 400000;
          "~anthropic/claude-sonnet-latest".contextWindow = 400000;
        };
        radius.modelOverrides."gemini-4-neon".contextWindow = 400000;
      };

      settings = {
        defaultModel = "gpt-6.3-astra";
        defaultProvider = "openai";
        defaultThinkingLevel = "xhigh";
        defaultProjectTrust = "always";
        enabledModels = [
          "openai/gpt-6.3-astra"
          "openrouter/~anthropic/claude-fable-latest"
          "openrouter/~anthropic/claude-opus-latest"
          "openrouter/~anthropic/claude-sonnet-latest"
          "radius/gemini-4-neon"
        ];
        compaction.enabled = true;
        defaultTools = [ "+codemode" ];
        # Pi installs extensions itself. Give it npm without adding it to PATH.
        npmCommand = [ "${pkgs.nodejs_24}/bin/npm" ];
        packages = [
          "npm:@nothumanwork/pi-tps@0.1.0"
          "npm:@nothumanwork/pi-worktree@0.1.0"
          "npm:@nothumanwork/pi-persistent-reasoning@0.3.0"
          "npm:@sanity-labs/pi-mcp-events@0.2.1"
        ];
        quietStartup = true;
        collapseChangelog = true;
      };
    };
  };
}
