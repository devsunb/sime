[[ $OSTYPE == darwin* ]] && (( $+commands[notifyutil] )) || return 0

_sime_command_key() {
  [[ $LASTWIDGET == *self-insert* && $KEYS == [[:alpha:]] ]] || return 0
  local -a words=(${(z)LBUFFER})
  case ${words[-1]-} in
  \"*\" | \'*\') ;;
  \"* | \'* | \$\'*) return 0 ;;
  esac
  notifyutil -p dev.sunb.inputmethod.sime.hold &!
  [[ -n $REX_BLOCK && -w $TTY ]] && print -rn -- $'\e]52;e;sime-hold\a' >$TTY
}

_sime_typeahead() {
  notifyutil -s dev.sunb.inputmethod.sime.typeahead $$ -p dev.sunb.inputmethod.sime.typeahead &!
}

autoload -Uz add-zle-hook-widget add-zsh-hook
zle -N _sime_command_key
add-zle-hook-widget line-pre-redraw _sime_command_key
add-zsh-hook preexec _sime_typeahead
