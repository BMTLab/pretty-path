#!/bin/bash

# Name: pretty-path.sh
# Author: Nikita Neverov (BMTLab)
# Version: 1.0.0
# Date: 2025-11-19
# License: MIT
#
# Description:
#   Pretty-print the PATH variable line by line with color coding
#   and quality-of-life analysis options.
#
#   Color Legend:
#     - Cyan:   Current Working Directory ('.' or empty entry).
#     - Blue:   User directory (inside $HOME or relative path).
#     - Green:  System directory (absolute path outside $HOME).
#     - Yellow: Path exists but is not a directory.
#     - Red:    Path does not exist.
#
#   Behavior:
#     - By default, prints the current environment's PATH.
#     - Can sort (-s) and deduplicate (-u) entries.
#     - Can annotate duplicates (-d) with their original index [dup#N].
#
# Usage:
#   pretty-path
#   pretty-path -s -u
#   pretty-path -d -P "/usr/bin:/bin:/usr/bin"
#
# Exit Codes:
#   0: Success.
#   1: PT_ERR_GENERAL
#      Generic error.
#   2: PT_ERR_USAGE
#      Invalid usage or arguments.
#
# Disclaimer:
#   Provided "as is". Uses ANSI color codes if stdout is a TTY
#   and NO_COLOR holds no value.

# Error codes (readonly; safe for repeated sourcing)
# bashsupport disable=BP5001
if [[ -z ${PT_ERR_GENERAL+x} ]]; then
  readonly PT_ERR_GENERAL=1
fi
if [[ -z ${PT_ERR_USAGE+x} ]]; then
  readonly PT_ERR_USAGE=2
fi

#######################################
# Print usage information.
#
# Outputs:
#   Usage text to stdout.
#######################################
function __pp_usage() {
  cat << 'EOF'
pretty-path - analyze and pretty-print the PATH variable

Usage:
  pretty-path [-P <PATH>] [-s] [-u] [-d] [-h]

Options:
  -P <PATH>   Use custom PATH string instead of the environment PATH.
  -s          Sort entries alphabetically (by their display form).
  -u          Remove duplicates (preserve the first occurrence).
  -d          Mark duplicates as [dup#N] (referencing 1-based index).
  -h, --help  Show this help and exit.

Colors:
  Colors go to a terminal only, so a pipe or a file gets plain text.
  Set NO_COLOR to a non-empty value to turn them off on a terminal too.

Examples:
  pretty-path                 # Visualize current PATH
  pretty-path -u              # Show deduplicated PATH
  pretty-path -P "$MANPATH"   # Visualize MANPATH
EOF
}

#######################################
# Print error message and return with code.
#
# Arguments:
#   1: Message text.
#   2: Return code (optional, default: PT_ERR_GENERAL).
#
# Outputs:
#   Error message to stderr.
#######################################
function __pp_error() {
  local -r message="$1"
  local -ir code="${2:-$PT_ERR_GENERAL}"

  printf 'ERROR: %s\n' "$message" >&2

  return "$code"
}

#######################################
# Expand "~" tilde to $HOME for filesystem checks.
#
# Arguments:
#   1: Path string.
# Outputs:
#   Echoes expanded path.
#######################################
function __pp_expand_tilde() {
  local input_path="$1"

  # Replace leading ~ with $HOME
  # shellcheck disable=SC2088
  if [[ $input_path == "~" || $input_path == "~/"* ]]; then
    input_path="${input_path/#\~/$HOME}"
  fi

  printf '%s' "$input_path"
}

#######################################
# Check if a path is considered a "user" path.
#
# Heuristic:
#   - Empty or '.' (CWD)
#   - Starts with ~
#   - Starts with $HOME
#   - Relative path (does not start with /)
#
# Arguments:
#   1: Raw entry (as it appears in PATH).
#   2: Expanded entry (tilde expanded).
#
# Returns:
#   0: If user path,
#   1: Otherwise.
#######################################
function __pp_is_user_path() {
  local -r raw_entry="$1"
  local -r expanded_path="$2"

  # CWD cases
  if [[ -z $raw_entry || $raw_entry == '.' ]]; then
    return 0
  fi

  # Tilde explicit
  # shellcheck disable=SC2088
  if [[ $raw_entry == "~" || $raw_entry == "~/"* ]]; then
    return 0
  fi

  # Subdirectory of HOME
  if [[ $expanded_path == "$HOME" || $expanded_path == "$HOME/"* ]]; then
    return 0
  fi

  # Relative path (not starting with /) is considered user-local context
  if [[ $raw_entry != /* ]]; then
    return 0
  fi

  return 1
}

#######################################
# De-duplicate array preserving the order of first occurrence.
#
# Arguments:
#   1: Name of input array (nameref).
#   2: Name of output array (nameref).
#######################################
function __pp_unique_array() {
  local -n _input_array="$1"
  local -n _output_array="$2"

  _output_array=()
  local -A seen_items_map=()
  local current_item

  for current_item in "${_input_array[@]}"; do
    if [[ -z ${seen_items_map[$current_item]+x} ]]; then
      _output_array+=("$current_item")
      seen_items_map["$current_item"]=1
    fi
  done
}

#######################################
# Sort an array of path strings alphabetically.
# Handles empty strings (treating them as '.') for sorting order.
#
# Arguments:
#   1: Name of input array (nameref).
#   2: Name of output array (nameref).
#######################################
function __pp_sort_array() {
  local -n _input_array_sort="$1"
  local -n _output_array_sort="$2"

  # We decorate entries with a sort key to handle empty strings nicely
  local -a keyed_entries=()
  local element sort_key

  for element in "${_input_array_sort[@]}"; do
    sort_key="$element"
    if [[ -z $sort_key ]]; then
      sort_key='.' # Treat empty as dot for sorting stability
    fi
    keyed_entries+=("$sort_key"$'\t'"$element")
  done

  # Sort using C locale and standard sort
  mapfile -t _output_array_sort < <(
    printf '%s\n' "${keyed_entries[@]}" \
      | LC_ALL=C sort \
      | cut -f2-
  )
}

#######################################
# Main function to visualize PATH.
#
# Arguments:
#   See usage.
#
# Returns:
#   0: On success.
#   Non-zero: On error.
#######################################
function pretty-path() {
  # Localize IFS to prevent global pollution
  local IFS=$'\n\t'

  local custom_path_string=''
  local should_sort=false
  local should_deduplicate=false
  local should_mark_duplicates=false
  # A shell that sources the script keeps OPTIND between calls,
  # so each call starts getopts again from its first argument.
  local OPTIND=1
  local option

  # Parse arguments
  # The option -: lets getopts read --help, as the option - with the value help.
  while getopts ':P:sudh-:' option; do
    case "$option" in
      P)
        custom_path_string="$OPTARG"
        ;;
      s)
        should_sort=true
        ;;
      u)
        should_deduplicate=true
        ;;
      d)
        should_mark_duplicates=true
        ;;
      h)
        __pp_usage

        return 0
        ;;
      -)
        if [[ "${OPTARG}" != 'help' ]]; then
          __pp_error "Invalid option: --${OPTARG}" "${PT_ERR_USAGE}" \
            || return "$?"
        fi

        __pp_usage

        return 0
        ;;
      :)
        __pp_error "Option -$OPTARG requires an argument." "$PT_ERR_USAGE" \
          || return "$?"
        ;;
      \?)
        __pp_error "Invalid option: -$OPTARG" "$PT_ERR_USAGE" \
          || return "$?"
        ;;
    esac
  done

  shift $((OPTIND - 1))

  if [[ $# -gt 0 ]]; then
    __pp_error "Unexpected arguments: $*" "$PT_ERR_USAGE" \
      || return "$?"
  fi

  # Default to env PATH if not provided
  if [[ -z $custom_path_string ]]; then
    custom_path_string="${PATH-}"
  fi

  # Define colors locally (safe for sourcing)
  local color_reset='' \
    color_green='' color_blue='' color_red='' \
    color_yellow='' color_cyan='' color_dim=''

  # Colors go to a terminal only, and NO_COLOR (https://no-color.org)
  # turns them off, so that a pipe, a file or an agent gets plain text.
  if [[ -z "${NO_COLOR:-}" && -t 1 ]]; then
    color_reset=$'\033[0m'
    color_green=$'\033[32m'  # System (valid)
    color_blue=$'\033[34m'   # User (valid)
    color_red=$'\033[31m'    # Missing
    color_yellow=$'\033[33m' # Not a dir
    color_cyan=$'\033[36m'   # CWD
    color_dim=$'\033[2m'     # Annotations
  fi

  # Split PATH into array
  local -a path_components=()
  IFS=':' read -ra path_components <<< "$custom_path_string"

  # Pre-calculate first occurrence indices for duplicate tagging (-d)
  # We map "PathString" -> "OriginalIndex (1-based)"
  local -A first_occurrence_map=()

  if [[ $should_mark_duplicates == true ]]; then
    local -i index_counter=0
    local path_item

    for path_item in "${path_components[@]}"; do
      index_counter=$((index_counter + 1))
      if [[ -z ${first_occurrence_map[$path_item]+x} ]]; then
        first_occurrence_map["$path_item"]="$index_counter"
      fi
    done
  fi

  # Apply transformations
  if [[ $should_deduplicate == true ]]; then
    local -a unique_components=()
    __pp_unique_array path_components unique_components
    path_components=("${unique_components[@]}")
  fi

  if [[ $should_sort == true ]]; then
    local -a sorted_components=()
    __pp_sort_array path_components sorted_components
    path_components=("${sorted_components[@]}")
  fi

  # Iterate and print
  local current_entry display_string expanded_entry
  local -i loop_counter=0 # Only for tracking iteration count

  for current_entry in "${path_components[@]}"; do
    loop_counter=$((loop_counter + 1))

    # Display string: empty -> '.'
    display_string="$current_entry"
    if [[ -z $display_string ]]; then
      display_string='.'
    fi

    # Expand for checking existence
    expanded_entry="$(__pp_expand_tilde "$current_entry")"
    if [[ -z $expanded_entry ]]; then
      expanded_entry='.'
    fi

    # Determine duplicate tag
    local annotation_tag=''
    if [[ $should_mark_duplicates == true ]]; then
      local -i first_seen_index="${first_occurrence_map[$current_entry]-0}"
      if [[ $first_seen_index -gt 0 ]]; then
        # If we are printing the raw list (unsorted, not deduped),
        # then strict duplicates are where loop_idx != original_idx.
        if [[ $should_sort == false && $should_deduplicate == false ]]; then
          if [[ $loop_counter -ne $first_seen_index ]]; then
            annotation_tag=" ${color_dim}[dup#${first_seen_index}]${color_reset}"
          fi
        elif [[ $should_deduplicate == false ]]; then
          # Sorted but not unique: duplicates exist
          annotation_tag=" ${color_dim}[orig#${first_seen_index}]${color_reset}"
        fi
      fi
    fi

    # Determine Color and Print
    if [[ $display_string == '.' ]]; then
      # CWD
      printf '%s%s%s%s\n' \
        "$color_cyan" \
        "$display_string" \
        "$color_reset" \
        "$annotation_tag"
    elif [[ -e $expanded_entry ]]; then
      if [[ -d $expanded_entry ]]; then
        if __pp_is_user_path "$current_entry" "$expanded_entry"; then
          # User Dir
          printf '%s%s%s%s\n' \
            "$color_blue" \
            "$display_string" \
            "$color_reset" \
            "$annotation_tag"
        else
          # System Dir
          printf '%s%s%s%s\n' \
            "$color_green" \
            "$display_string" \
            "$color_reset" \
            "$annotation_tag"
        fi
      else
        # Not a Directory
        printf '%s%s%s%s\n' \
          "$color_yellow" \
          "$display_string" \
          "$color_reset" \
          "$annotation_tag"
      fi
    else
      # Missing
      printf '%s%s%s%s\n' \
        "$color_red" \
        "$display_string" \
        "$color_reset" \
        "$annotation_tag"
    fi
  done

  return 0
}

# Execution Guard:
# If the script is executed directly (not sourced), run the main function.
# If sourced, do nothing (just load the function).
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  pretty-path "$@"
  exit_code=$?

  exit "$exit_code"
fi
### End
