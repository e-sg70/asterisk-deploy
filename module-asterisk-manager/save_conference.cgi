#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Save a conference

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('conferences') || &error($text{'eacl'});

my $name = $in{'name'};
my $num = $in{'number'};
if ($in{'create'}) {
	&error($text{'conf_ename'}) if (!&valid_id($name));
	&error(&text('conf_eexists', &html_escape($name)))
		if (defined(&get_conference($name)));
	}
else {
	&error($text{'conf_ename'}) if (!&valid_id($name));
	&error(&text('conf_enoexists', &html_escape($name)))
		if (!defined(&get_conference($name)));
	}
&error(&text('index_invalid', $text{'conf_number'}))
	if ($num eq '' || !&valid_id($num));
&error(&text('index_invalid', $text{'conf_max'}))
	if ($in{'max_members'} ne '' && !&valid_int($in{'max_members'}, 2, 500));
&error(&text('index_invalid', $text{'conf_pin'}))
	if ($in{'pin'} ne '' && $in{'pin'} !~ /^\d{2,10}$/);

&save_conference({ 'name' => $name,
	      'create' => $in{'create'},
	      'number' => $num,
	      'pin' => $in{'pin'},
	      'max_members' => $in{'max_members'},
	      'record' => $in{'record'} eq '1',
	      'announce' => $in{'announce'} eq '1',
	      'sample_rate' => $in{'sample_rate'},
	      });

&reload_confbridge();
&reload_dialplan_only();
&redirect("list_conferences.cgi?saved=".&urlize($name));
