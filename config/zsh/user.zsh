#  Startup 
# Commands to execute on startup (before the prompt is shown)
# Check if the interactive shell option is set
if [[ $- == *i* ]]; then
    # This is a good place to load graphic/ascii art, display system information, etc.
    if command -v pokego >/dev/null; then
        pokego --no-title -r 1,3,6
    elif command -v pokemon-colorscripts >/dev/null; then
        pokemon-colorscripts --no-title -r 1,3,6
#    elif command -v fastfetch >/dev/null; then
        # if do_render "image"; then
         #    fastfetch --logo-type kitty
         #fi
     #fi
    fi
fi

#   Overrides 
# HYDE_ZSH_NO_PLUGINS=1 # Set to 1 to disable loading of oh-my-zsh plugins, useful if you want to use your zsh plugins system 
# unset HYDE_ZSH_PROMPT # Uncomment to unset/disable loading of prompts from HyDE and let you load your own prompts
HYDE_ZSH_COMPINIT_CHECK=24 # Check compinit cache once per 24h instead of every hour
ZSH_DISABLE_COMPFIX=true
DISABLE_AUTO_UPDATE=true
ZSH_COMPDUMP="${ZDOTDIR:-$HOME/.config/zsh}/.zcompdump"
ZSH_AUTOSUGGEST_MANUAL_REBIND=1 # Bind widgets once instead of re-wrapping 300+ ZLE widgets on every Enter
zstyle ':omz:alpha:lib:git' async-prompt no # Starship already renders git prompt
setopt TRANSIENT_RPROMPT # Clear RPROMPT from past lines so resize/fullscreen never strands clocks mid-screen
ZLE_RPROMPT_INDENT=2 # Reserve 1 extra col so 2-cell Nerd Font clock glyph never wraps last digit on resize
# HYDE_ZSH_OMZ_DEFER=1 # Set to 1 to defer loading of oh-my-zsh plugins ONLY if prompt is already loaded

if [[ ${HYDE_ZSH_NO_PLUGINS} != "1" ]]; then
    #  OMZ Plugins 
    # manually add your oh-my-zsh plugins here
    plugins=(
        "sudo"
    )
fi

export DOCKER_CLI_EXPERIMENTAL=enabled
alias dock=~/docker.sh
# Monitor Swap Aliases
alias desk="~/monitor.sh --desk"
alias tv="~/monitor.sh --tv"
alias dd="docker exec -it training-test /bin/bash"
