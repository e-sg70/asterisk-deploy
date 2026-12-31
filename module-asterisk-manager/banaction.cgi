#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Manually ban or unban a host in a fail2ban jail

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('security') || &error($text{'eacl'});

my $jail = $in{'jail'} ne '' ? $in{'jail'} :
	   ($config{'fail2ban_jail'} || 'asterisk');
my $ip = $in{'ip'};
my $action = $in{'action'} eq 'unban' ? 'unban' : 'ban';

&error(&text('sec_eip', &html_escape($ip))) if (!&check_ipaddress($ip));

if ($action eq 'ban') {
	&f2b_ban($jail, $ip);
	&redirect("security.cgi?saved=1&banned=".&urlize($ip));
	}
else {
	&f2b_unban($jail, $ip);
	&redirect("security.cgi?unbanned=".&urlize($ip));
	}
