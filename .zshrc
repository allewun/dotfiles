#==============================================================================
# .zshrc (2013-2026)
# - Allen Wu
#==============================================================================

typeset -U PATH
export DOTFILE_PATH=~/dotfiles
export PATH=~/Library/Python/3.9/bin:~/homebrew/bin:~/.rbenv/shims:/usr/local/bin:/usr/local:/sbin:/usr/sbin:/usr/local/sbin:$PATH:/usr/local/opt/coreutils/libexec/gnubin:$DOTFILE_PATH/scripts:/usr/local/opt/fzf/bin:/Applications/Sublime\ Text.app/Contents/SharedSupport/bin

#======================================
# Shell integrations
#======================================

# rbenv
if hash rbenv &> /dev/null; then
  eval "$(rbenv init -)";
fi

# autojump
if hash brew &>/dev/null; then
  [[ -s $(brew --prefix)/etc/autojump.sh ]] && . $(brew --prefix)/etc/autojump.sh
fi

# iterm
source "$DOTFILE_PATH/zsh/iterm2_shell_integration.zsh"

# fzf
if hash fzf &> /dev/null; then
  [[ $- == *i* ]] && source "/usr/local/opt/fzf/shell/completion.zsh" 2> /dev/null
fi

# broot
if hash broot &>/dev/null; then
  if [[ -f ~/Library/Preferences/org.dystroy.broot/launcher/bash/br ]]; then
    source ~/Library/Preferences/org.dystroy.broot/launcher/bash/br
  elif [[ -f  ~/.config/broot/launcher/bash/br ]]; then
    source ~/.config/broot/launcher/bash/br
  fi
fi

#======================================
# Prompt
#======================================

setopt PROMPT_SUBST

export GIT_PS1_SHOWDIRTYSTATE=1
export GIT_PS1_SHOWUPSTREAM=auto

# source prompt files
for p in $DOTFILE_PATH/zsh/prompts/*.sh(N);
  do source $p
done

# prompt
__aw_prompt() {
  local NEWLINE=$'\n'
  local GIT_PROMPT='%F{cyan}$(__git_ps1 " [%s]")%f' # git in cyan
  local HG_PROMPT='%F{yellow}$(_hg_prompt " [%s]")%f' # hg in yellow
  local REL_PATH='%F{green}%~%f' # relative path in green
  local HOSTNAME=$([[ -n "$SSH_CONNECTION" ]] && echo '%m' || echo '')
  local TEXT_ENTRY="${HOSTNAME}$ " # right before the cursor
  echo "${NEWLINE}%{$(iterm2_prompt_mark)%}${REL_PATH}${GIT_PROMPT}${HG_PROMPT}${NEWLINE}${TEXT_ENTRY}"
}
export PS1=$(__aw_prompt)

# directory in terminal tab title
function precmd() { echo -ne "\e]1;${PWD##*/}\a" }


#======================================
# Key bindings
#======================================

autoload -U history-search-end

zle -N history-beginning-search-backward-end history-search-end
zle -N history-beginning-search-forward-end history-search-end

bindkey "^[[A" history-beginning-search-backward-end
bindkey "^[[B" history-beginning-search-forward-end
bindkey "^[[3~" delete-char
bindkey "^[[1;3C" forward-word
bindkey "^[[1;3D" backward-word
bindkey '^[^?' backward-kill-word
bindkey "^[[3;3~" kill-word

# ctrl-z toggle (http://serverfault.com/a/225821)
function ctrlz () {
  if [[ $#BUFFER -eq 0 ]]; then
    fg
    zle redisplay
  else
    zle push-input
  fi
}
zle -N ctrlz
bindkey '^Z' ctrlz


#======================================
# zsh completion
#======================================

setopt EXTENDED_GLOB
setopt GLOB_COMPLETE
setopt DOTGLOB

autoload -Uz compinit && compinit

# mostly from: https://github.com/scriptingosx/dotfiles/blob/master/zshrc

# case insensitive autocomplete
zstyle ':completion:*' matcher-list 'm:{[:lower:][:upper:]}={[:upper:][:lower:]}' 'm:{[:lower:][:upper:]}={[:upper:][:lower:]} l:|=* r:|=*' 'm:{[:lower:][:upper:]}={[:upper:][:lower:]} l:|=* r:|=*' 'm:{[:lower:][:upper:]}={[:upper:][:lower:]} l:|=* r:|=*'

# show descriptions when autocompleting
zstyle ':completion:*' auto-description 'specify: %d'

# partial completion suggestions
zstyle ':completion:*' list-suffixes true
zstyle ':completion:*' expand prefix suffix

# list with colors
zstyle ':completion:*' list-colors ''

# menu selection
zstyle ':completion:*' menu select

compdef g=git


#======================================
# Aliases
#======================================

alias sudo="sudo " # allow sudo with aliases

# configs
alias zshrc=" v ~/.zshrc && src"
alias vimrc=" vim ~/.vimrc"
alias gitconfig=" v ~/.gitconfig"
alias hgrc=" v ~/.hgrc"
alias clmd=" v ~/.claude/CLAUDE.md"
alias src=" exec zsh -l && echo Reloaded .zshrc" # https://news.ycombinator.com/item?id=23309427

# macOS applications
alias preview=" open -a Preview"
alias tower=" open -a Tower ."
alias ql=' qlmanage -p "$@" > /dev/null 2>&1'
alias f=" finder"

# sublime
s() {
  if hash subl &>/dev/null; then
    # if no positional args ($@), open '.'
    subl "${@:-.}";
  elif hash rmate &>/dev/null; then
    rmate -n "${@:-.}";
  else
    echo "Couldn't open files with sublime"
  fi
}

ss() {
  # s (new window)
  if hash subl &>/dev/null; then
    # if no positional args ($@), open '.'
    subl -n "${@:-.}";
  else
    echo "Couldn't open files with sublime"
  fi
}

# ffmpeg

ffmpeg265 () {
  if [[ -z "$1" ]]; then
    echo "Usage: ffmpeg265 input [output] [ffmpeg flags]"
    return 1
  fi

  local input="$1"
  shift

  local destination

  # If next arg does not start with "-", treat it as output filename
  if [[ -n "$1" && "$1" != -* ]]; then
    destination="$1"
    shift
  else
    # foo.xyz -> foo-x265.mp4
    destination="${input:r}-x265.mp4"
  fi

  ffmpeg -i "$input" \
    -c:v libx265 \
    -pix_fmt yuv420p \
    -preset slow \
    -crf 22 \
    -tag:v hvc1 \
    "$@" \
    "$destination"
}

# Smaller files for the same quality: 10-bit, slower preset, and everything
# except data streams carried over (audio untouched, chapters, subs, metadata)
ffmpeg265-slow () {
  if [[ -z "$1" ]]; then
    echo "Usage: ffmpeg265-slow input [output] [ffmpeg flags]"
    return 1
  fi

  local input="$1"
  shift

  local destination

  # If next arg does not start with "-", treat it as output filename
  if [[ -n "$1" && "$1" != -* ]]; then
    destination="$1"
    shift
  else
    # foo.xyz -> foo-x265.mp4
    destination="${input:r}-x265.mp4"
  fi

  # Keep audio bit-exact when MP4 can hold it, transcode only when it can't
  local acodec=$(ffprobe -v error -select_streams a:0 \
    -show_entries stream=codec_name -of csv=p=0 "$input")

  local -a audio
  case "$acodec" in
    (aac|alac|mp3|ac3|eac3|opus|"") audio=(-c:a copy) ;;
    (*) audio=(-c:a aac -b:a 192k) ;;
  esac

  ffmpeg -i "$input" \
    -map 0 -map -0:d \
    -map_chapters 0 \
    -map_metadata 0 \
    -c:v libx265 \
    -pix_fmt yuv420p10le \
    -preset slower \
    -crf 23 \
    -tag:v hvc1 \
    "${audio[@]}" \
    -c:s mov_text \
    -fps_mode passthrough \
    -movflags +faststart \
    "$@" \
    "$destination"
}

# directory shortcuts
alias desk=" cd ~/Desktop/"
alias deks=desk
alias dropbox="cd ~/Dropbox/"
alias sim="cd ~/Library/Application\ Support/iPhone\ Simulator/"
alias firefox="cd ~/Library/Application\ Support/Firefox/Profiles/*.default/"
alias sublime="cd ~/Library/Application\ Support/Sublime\ Text\ 3/"
alias pwdcp="pwd | tr -d '\n' | pbcopy"
js() { (j "$1"; s) }

# ls
# trailing slash for dirs, colors, human-readable filesizes
if [[ "$OSTYPE" == "darwin"* ]]; then
  alias ls=' ls -AFGh'
elif [[ "$OSTYPE" == "linux-gnu" ]]; then
  alias ls=' ls -AFh --color=always'
fi

# cd
alias ..=' cd ..'
alias ...=' cd ../..'
alias ....=' cd ../../..'
alias .....=' cd ../../../..'
alias cd='smartcd'
smartcd () {
  if [ $# -eq 0 ]; then
    builtin cd ~;
  else
    if [ -f "$1" ]; then
      builtin cd "$(dirname "$1")"
    else
      builtin cd "$1"
    fi
  fi
  return $?
}

# mkdir
alias mkdir='mkdir -p'

# git
alias gti='git'
alias git--=' git checkout -- .'

# grep
alias grep='grep --color=auto'

# copy/paste
alias copy='pbcopy'
alias paste='pbpaste'
alias copypath='pwd | tr -d "\r\n" | pbcopy'
alias clearclip='echo -n "" | pbcopy'
alias clipclear='clearclip'

# hash
alias sha1='openssl sha1'
alias sha256='shasum -a 256'
alias sha512='shasum -a 512'
alias md5='openssl md5'

# networking
alias ip='dig +short myip.opendns.com @resolver1.opendns.com'
alias lip='ifconfig | grep "inet " | grep -v "127.0.0.1" | cut -d" " -f2'
alias geoip='curl -s "http://ip-api.com/json/$(ip)" | jsonc'
alias headers='curl -I'
alias airport="/System/Library/PrivateFrameworks/Apple80211.framework/Versions/Current/Resources/airport"

# ruby/rails
alias rs='rails s'
alias rc='rails c'
alias irb='irb -r irb/completion'
alias be='bundle exec'

# vim
alias v='vim -c "'"'"'\""' # open to last position

# ocaml
alias ocaml="rlwrap ocaml"

# misc
tree() { command tree -CF $* | less }
alias treehash="tree -h --du"
alias json="python -m json.tool"
alias jsonc="json | pygmentize -f terminal256 -l javascript -O style=monokai"
alias curl="noglob curl" # prevent zsh from treating ? as wildcard in URLs
alias pubkey="pbcopy < ~/.ssh/id_rsa.pub && echo Copied public ssh key."
alias gcc49="gcc-4.9 -fdiagnostics-color=auto"
alias gcc42="gcc-4.2"
alias pythonserver="python -m SimpleHTTPServer"
alias pythonhttpsserver="python3 ~/dotfiles/scripts/https-server/pythonhttpsserver.py"
alias cats="pygmentize -g -f terminal256"
alias urldecode='python -c "import sys, urllib as ul; print ul.unquote_plus(sys.argv[1])"'
alias urlencode='python -c "import sys, urllib as ul; print ul.quote_plus(sys.argv[1])"'
alias uuid='uuidgen | tee "$(tty)" | tr -d "\n" | pbcopy'
alias bepi='bundle exec pod install'
alias imagediff='git difftool development..$(git rev-parse --abbrev-ref HEAD) -- "*.png"'
alias imageoptim='/Applications/ImageOptim.app/Contents/MacOS/ImageOptim'
alias fixcalendar='launchctl stop com.apple.CalendarAgent'
alias jqsample='jq "walk(if type == \"array\" then (if length > 0 then [.[0]] else . end) else . end)"'
alias cc='claude'
alias icat='imgcat'

ccedit() {
  local tmpfile current new
  tmpfile=$(mktemp)
  current=$(grep "^alias cc=" ~/.zshrc | head -1 | sed "s/^alias cc='\\(.*\\)'$/\\1/")
  print -n "$current" > "$tmpfile"
  vim "$tmpfile"
  new=$(<"$tmpfile")
  rm -f "$tmpfile"
  sed -i "s|^alias cc=.*|alias cc='${new}'|" ~/.zshrc
  alias cc="$new"
  echo "Updated alias cc='$new'"
}

# dot() { cd $DOTFILE_PATH }
dots() { s "$DOTFILE_PATH" "${DOTFILE_PATH}-private" }

#======================================
# History
#======================================

HISTFILE=~/.zsh_history
HISTSIZE=100000000
SAVEHIST=100000000
HISTORY_IGNORE="(ls|cd|cd ..|pwd|hist|forget|man|md|s|f|dot|dots|tower)"

setopt INC_APPEND_HISTORY
setopt HIST_IGNORE_DUPS
setopt HIST_IGNORE_SPACE
setopt EXTENDED_HISTORY
setopt SHARE_HISTORY

#======================================
# Environment Variables
#======================================

# common
export TERM="xterm-256color"
export EDITOR="vim"
export PAGER="less"

# color man pages
export LESS="-iRc"
export LESS_TERMCAP_mb=$'\E[0;36m'     # cyan
export LESS_TERMCAP_md=$'\E[0;36m'     # cyan
export LESS_TERMCAP_me=$'\E[0m'
export LESS_TERMCAP_se=$'\E[0m'
export LESS_TERMCAP_so=$'\E[0;30;103m' # highlighted text
export LESS_TERMCAP_ue=$'\E[0m'
export LESS_TERMCAP_us=$'\E[0;33m'     # yellow

# bat
export BAT_PAGER="less -RF"

# ls colors
export LSCOLORS=dxfxcxdxbxegedabagacad # bsd
export LS_COLORS="di=33:ln=35:so=32:pi=33:ex=31:bd=34;46:cd=34;43:su=30;41:sg=30;46:tw=30;42:ow=30;43" # linux

# tree colors
export TREE_COLORS='di=33;40:ln=35;40:so=32;40:pi=33;40:ex=31;40:bd=34;46:cd=34;43:su=0;41:sg=0;46:tw=0;42:ow=0;43:'

# grep colors
export GREP_COLOR='04;93' # yellow, underlined matches

# ack colors
export ACK_COLOR_FILENAME='underline cyan'
export ACK_COLOR_MATCH='underline yellow'
export ACK_COLOR_LINENO='cyan'

# fzf
export FZF_DEFAULT_OPTS="--ansi --preview-window 'right:60%' --preview 'bat --color=always --style=plain --line-range :300 {}'"

# homebrew
export HOMEBREW_NO_AUTO_UPDATE=1

# zsh
autoload -U colors && colors

#======================================
# Functions
#======================================
[[ -f "$DOTFILE_PATH/zsh/functions.sh" ]] && source "$DOTFILE_PATH/zsh/functions.sh"


#======================================
# Miscellaneous
#======================================

setopt AUTO_PUSHD
setopt PUSHD_IGNORE_DUPS

# speed up git completion
__git_files () {
  _wanted files expl 'local files' _files
}

# automatically 'ls' after 'cd'
function chpwd() {
  [[ -o interactive ]] || return
  emulate -L zsh
  ls
}

# bat for compressed files
# https://github.com/sharkdp/bat/issues/237#issuecomment-566495835
function zbat() {
  if [[ -z "$1" ]]; then
    echo "Usage: zbat container.zip file.json"
  fi
  [[ "$2" =~ '([^\.]+)$' ]] && EXTENSION=$MATCH
  unzip -p "$1" "$2" | bat -l "$EXTENSION"
}

function hex_to_rgb() {
  local hex="${1#\#}"
  R=$((16#${hex:0:2}))
  G=$((16#${hex:2:2}))
  B=$((16#${hex:4:2}))
}

function set_iterm_bgcolor() {
  local R=$1 G=$2 B=$3
  printf "\033]11;rgb:%02x/%02x/%02x\033\\" $R $G $B
}

function set_iterm_bgcolor_hex() {
  local R G B
  hex_to_rgb "$1"
  set_iterm_bgcolor $R $G $B
}

function set_iterm_tab_color() {
  local R=$1 G=$2 B=$3
  printf "\033]6;1;bg;red;brightness;$R\a"
  printf "\033]6;1;bg;green;brightness;$G\a"
  printf "\033]6;1;bg;blue;brightness;$B\a"
}

function set_iterm_tab_color_hex() {
  local R G B
  hex_to_rgb "$1"
  set_iterm_tab_color $R $G $B
}

function reset_iterm_tab_color() {
  printf "\033]6;1;bg;*;default\a"
}

#======================================
# Temporary stuff
#======================================

alias temp="cd ~/temp"

#======================================
# Private
#======================================

if [[ -d "${DOTFILE_PATH}-private/autocomplete" ]]; then
  fpath=($fpath "${DOTFILE_PATH}-private/autocomplete")
fi

if [[ -f "${DOTFILE_PATH}-private/.zshrc" ]]; then
  source "${DOTFILE_PATH}-private/.zshrc"
fi
