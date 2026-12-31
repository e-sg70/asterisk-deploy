#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Open a firewall port via ufw

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('firewall') || &error($text{'eacl'});

my $port = $in{'port'};
my $proto = $in{'proto'} eq 'tcp' ? 'tcp' : 'udp';
&error(&text('index_invalid', $text{'fw_port'}))
	if ($port !~ /^\d+(?::\d+)?$/);
&ufw_allow($port, $proto, 'asterisk-manager');
&redirect("firewall.cgi?opened=".&urlize("$port/$proto"));
