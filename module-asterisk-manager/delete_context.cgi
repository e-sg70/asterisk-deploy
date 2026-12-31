#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Delete a dialplan context

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('dialplan') || &error($text{'eacl'});

my $file = $in{'file'} ne '' ? $in{'file'} : $config{'extensions_file'};
my $name = $in{'name'};
&error($text{'ctx_ename'}) if (!&valid_context_name($name));
&error(&text('ctx_enoexists', &html_escape($name)))
	if (!defined(&read_context_block($file, $name)));

&delete_context_block($file, $name);
&webmin_log('delete', 'context', $name, { });

&redirect("dialplan.cgi?deleted=".&urlize($name));
