#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Save a dialplan context

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('dialplan') || &error($text{'eacl'});

my $file = $in{'file'} ne '' ? $in{'file'} : $config{'extensions_file'};
&error(&text('logs_efile', &html_escape($file))) if (!-r $file);

my $name = $in{'name'};
my $block = $in{'block'};

if ($in{'create'}) {
	&error($text{'ctx_ename'}) if (!&valid_context_name($name));
	&error(&text('ctx_eexists', &html_escape($name)))
		if (defined(&read_context_block($file, $name)));
	# ensure the block contains a proper header
	if ($block !~ /^\s*\[\Q$name\E\]/m) {
		$block = "[$name]\n".$block;
		}
	}
else {
	&error($text{'ctx_ename'}) if (!&valid_context_name($name));
	&error(&text('ctx_enoexists', &html_escape($name)))
		if (!defined(&read_context_block($file, $name)));
	}

&write_context_block($file, $name, $block);
&webmin_log($in{'create'} ? 'create' : 'modify', 'context', $name, { });

if ($in{'reload'}) {
	&run_cli('dialplan reload');
	&redirect("dialplan.cgi?saved=".&urlize($name)."&reloaded=1");
	}
&redirect("dialplan.cgi?saved=".&urlize($name));
