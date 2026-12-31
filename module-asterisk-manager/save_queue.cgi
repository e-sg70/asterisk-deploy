#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Save a queue

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('queues') || &error($text{'eacl'});

my $name = $in{'name'};
if ($in{'create'}) {
	&error($text{'q_ename'}) if (!&valid_id($name));
	&error(&text('q_eexists', &html_escape($name)))
		if (defined(&get_queue($name)));
	}
else {
	&error($text{'q_ename'}) if (!&valid_id($name));
	&error(&text('q_enoexists', &html_escape($name)))
		if (!defined(&get_queue($name)));
	}
&error(&text('index_invalid', $text{'q_timeout'}))
	if ($in{'timeout'} ne '' && !&valid_int($in{'timeout'}, 1, 600));
&error(&text('index_invalid', $text{'q_wrap'}))
	if ($in{'wrapuptime'} ne '' && !&valid_int($in{'wrapuptime'}, 0, 300));

my @members = grep { /\S/ } split(/\r?\n/, $in{'members'});

&save_queue({ 'name' => $name,
	 'create' => $in{'create'},
	 'strategy' => $in{'strategy'},
	 'timeout' => $in{'timeout'},
	 'wrapuptime' => $in{'wrapuptime'},
	 'musicclass' => $in{'musicclass'},
	 'maxcalls' => $in{'maxcalls'},
	 'members' => \@members });

&redirect("queues.cgi?saved=".&urlize($name));
