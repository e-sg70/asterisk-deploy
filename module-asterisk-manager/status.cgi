#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# PJSIP runtime status : endpoints, contacts, registrations, aors

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'status_title'}, "", undef, 1, 1);
&acl_can('status') || &error($text{'eacl'});

my @items = (
	[ 'pjsip show endpoints', $text{'status_endpoints'} ],
	[ 'pjsip show contacts', $text{'status_contacts'} ],
	[ 'pjsip show registrations', $text{'status_regs_out'} ],
	[ 'pjsip show aors', $text{'status_aors'} ],
	);

foreach my $i (@items) {
	print &ui_subheading($i->[1]);
	print "<pre class='am_logview'>";
	my $out = &run_cli($i->[0]);
	if ($out eq '') {
		print &html_escape($text{'status_none'});
		}
	else {
		print &html_escape($out);
		}
	print "</pre>\n";
	}

&ui_print_footer("index.cgi", $text{'index_return'});
