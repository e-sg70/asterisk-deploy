#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Add / remove whitelist entries (fail2ban ignoreip)

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('security') || &error($text{'eacl'});

my $ip = $in{'ip'};
my $action = $in{'action'} eq 'del' ? 'del' : 'add';

if ($action eq 'add') {
	&f2b_whitelist_add($ip);
	}
else {
	&f2b_whitelist_del($ip) || &error(&text('sec_wl_eext', &html_escape($ip)));
	}
&f2b_reload_quiet();
&redirect("security.cgi?saved=1&wl=".&urlize($ip));
