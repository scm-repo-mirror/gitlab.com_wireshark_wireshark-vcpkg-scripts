#!/bin/bash

ruby_dir=$( realpath "$( dirname "$0" )/../ruby" )
this=$( basename "$0" )
exec "$ruby_dir/bin/ruby" "$ruby_dir/bin/$this" "$@"
