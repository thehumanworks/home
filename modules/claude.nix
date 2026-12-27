{ lib, pkgs, ... }:
let
  # Keep nixpkgs' wrapper and Linux fixups, but pin Anthropic's latest binaries.
  # https://downloads.claude.ai/claude-code-releases/<version>/manifest.zst.json
  hashes = {
    darwin-arm64 = "10d701d71c8f1905ae74e59ce61f726a2a2e728f4759c0d3d8e700e15ea6d817";
    linux-x64 = "b6c7bb2d1f4e027908d26d995486368c4e28b394a9f2534d3dadfbc1660b3612";
    linux-arm64 = "06b31a022bdd171be6f45e47456ef284a6f0219c697a7ca806373a8c97e5d3fa";
  };
  claude-code = pkgs.claude-code.override {
    manifest = {
      version = "2.1.358";
      platforms = lib.mapAttrs (_: checksum: {
        binary = "claude.zst";
        inherit checksum;
      }) hashes;
    };
  };

  modelSettings = {
    model = "claude-opus-5-6";
    # Used unless the Agent call or the subagent's own definition names a model.
    env.CLAUDE_CODE_SUBAGENT_MODEL = "claude-sonnet-5-6";
    attribution = {
      commit = "";
      pr = "";
      sessionUrl = false;
    };
    modelSettings = {
      "claude-opus-5-6" = {
        effortLevel = "high";
      };
      "claude-opus-5-5" = {
        effortLevel = "xhigh";
      };
      "claude-fable-5-2" = {
        effortLevel = "high";
      };
    };
    switchModelsOnFlag = false;
    effortLevel = "high";
    advisorModel = "fable";
    alwaysThinkingEnabled = true;
    outputStyle = "Default";
    showThinkingSummaries = true;
    teammateDefaultModel = "claude-opus-5-6";
  };

  harnessSettings = {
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
  };

  cacheSettings = {
    promptCacheTtl = "1h";
    subagentPromptcacheTtl = "1h";
  };

  contextManagementSettings = {
    autoCompactEnabled = true;
    autoCompactWindow = 400000;
    autoMemoryEnabled = true;
    idleCompaction = true;
  };

  tuiSettings = {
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
in
{
  nixpkgs.config.allowUnfreePackages = [ "claude-code" ];

  programs.claude-code = {
    enable = true;
    package = claude-code;
    enableMcpIntegration = true;
    mutableSettings = false;
    settings = lib.mkMerge [
      modelSettings
      harnessSettings
      cacheSettings
      contextManagementSettings
      tuiSettings
    ];
  };
}
