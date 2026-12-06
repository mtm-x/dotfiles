    # Ctrl-R fzf completion (cached)
    if command -v fzf &>/dev/null; then
        local _fzf_cache="${XDG_CACHE_HOME:-$HOME/.cache}/fzf"
        local _fzf_init="$_fzf_cache/init.zsh"
        local _fzf_bin="$(command -v fzf)"
        if [[ ! -r "$_fzf_init" || "$_fzf_bin" -nt "$_fzf_init" ]]; then
            mkdir -p "$_fzf_cache"
            fzf --zsh >| "$_fzf_init"
        fi
        source "$_fzf_init"
    fi
