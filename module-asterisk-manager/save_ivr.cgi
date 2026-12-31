#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Save an IVR

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('ivr') || &error($text{'eacl'});

my $name = $in{'name'};
if ($in{'create'}) {
	&error($text{'ivr_ename'}) if (!&valid_id($name));
	&error(&text('ivr_eexists', &html_escape($name)))
		if (defined(&get_ivr($name)));
	}
else {
	&error($text{'ivr_ename'}) if (!&valid_id($name));
	&error(&text('ivr_enoexists', &html_escape($name)))
		if (!defined(&get_ivr($name)));
	}
&error(&text('index_invalid', $text{'ivr_timeout'}))
	if ($in{'timeout'} ne '' && !&valid_int($in{'timeout'}, 1, 60));
&error(&text('index_invalid', $text{'ivr_greeting'}))
	if ($in{'greeting'} ne '' && $in{'greeting'} !~ /^[\w\-\/]+$/);

my @options;
for(my $i=0; $i<20; $i++) {
	last if (!exists($in{"opt_digit_$i"}) && !exists($in{"opt_target_$i"}));
	next if ($in{"opt_digit_$i"} eq '' || $in{"opt_target_$i"} eq '');
	&error(&text('ivr_eopt'))
		if ($in{"opt_digit_$i"} !~ /^[0-9*#]{1,4}$/);
	push(@options, [ $in{"opt_digit_$i"}, $in{"opt_target_$i"} ]);
	}

&save_ivr({ 'name' => $name,
	'create' => $in{'create'},
	'greeting' => $in{'greeting'},
	'timeout' => $in{'timeout'} ne '' ? $in{'timeout'} : 5,
	'options' => \@options,
	'invalid' => $in{'invalid'},
	'timeout_target' => $in{'timeout_target'},
	'operator' => $in{'operator'} });

&redirect("ivr.cgi?saved=".&urlize($name));
