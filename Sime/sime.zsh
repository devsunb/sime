[[ $OSTYPE == darwin* ]] && (( $+commands[notifyutil] )) || return 0

_sime_typing_command() {
  [[ $LASTWIDGET == *self-insert* && $KEYS == [[:alpha:]] ]] || return 1
  local -a words=(${(z)LBUFFER})
  case ${words[-1]-} in
  \"*\" | \'*\') ;;
  \"* | \'* | \$\'*) return 1 ;;
  esac
}

_sime_command_key() {
  _sime_typing_command || return 0
  if [[ -n $REX_BLOCK ]]; then
    notifyutil -s dev.sunb.inputmethod.sime.shellhold $$ -p dev.sunb.inputmethod.sime.shellhold &!
  else
    notifyutil -p dev.sunb.inputmethod.sime.hold &!
  fi
}

_sime_typeahead() {
  notifyutil -s dev.sunb.inputmethod.sime.typeahead $$ -p dev.sunb.inputmethod.sime.typeahead &!
}

autoload -Uz add-zle-hook-widget add-zsh-hook
zle -N _sime_command_key
add-zle-hook-widget line-pre-redraw _sime_command_key
add-zsh-hook preexec _sime_typeahead
