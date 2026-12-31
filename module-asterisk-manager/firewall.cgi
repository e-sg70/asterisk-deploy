#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Firewall (ufw) helper : status checklist and one-click allow

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'fw_title'}, "", undef, 1, 1);
&acl_can('firewall') || &error($text{'eacl'});

if ($in{'opened'}) {
	print &ui_alert(&text('fw_opened', &html_escape($in{'opened'})),
			'success');
	}

if (!&ufw_installed()) {
	print &ui_alert($text{'fw_noufw'}, 'warning');
	print "<p>".&text('sec_install_hint', 'ufw'),"<p>\n";
	&ui_print_footer("index.cgi", $text{'index_return'});
	return;
	}

my ($rtpstart, $rtpend) = &rtp_port_range();
my @rules = (
	[ 5060, 'udp', $text{'fw_sip_udp'} ],
	[ 5060, 'tcp', $text{'fw_sip_tcp'} ],
	[ $rtpstart, 'udp', &text('fw_rtp', $rtpstart, $rtpend) ],
	);

# List every RTP port only if range is small; else a range rule
my $rtp_open = &ufw_port_open($rtpstart, 'udp');
if ($rtpend - $rtpstart > 10) {
	# check the range rule form "10000:20000/udp"
	my $st = &ufw_status();
	$rtp_open = 1 if (defined($st) && $st =~ /$rtpstart:$rtpend\/udp/i);
	}

print &ui_subheading($text{'fw_status'});
my $st = &ufw_status();
if (defined($st)) {
	my $active = ($st =~ /^Status:\s*active/i) ? 1 : 0;
	print &ui_alert($active ? $text{'fw_active'} : $text{'fw_inactive'},
			$active ? 'success' : 'warning');
	}

print &ui_subheading($text{'fw_needed'});
print &ui_columns_start([ $text{'fw_port'}, $text{'fw_purpose'},
			  $text{'fw_state'}, "" ]);
print &ui_columns_row([
	"5060/udp", $text{'fw_sip_udp'},
	&ufw_port_open(5060,'udp') ? $text{'fw_open'} : $text{'fw_closed'},
	&ufw_port_open(5060,'udp') ? '' :
	&ui_link("firewall_open.cgi?port=5060&proto=udp",
		 $text{'fw_open_btn'}) ]);
print &ui_columns_row([
	"5060/tcp", $text{'fw_sip_tcp'},
	&ufw_port_open(5060,'tcp') ? $text{'fw_open'} : $text{'fw_closed'},
	&ufw_port_open(5060,'tcp') ? '' :
	&ui_link("firewall_open.cgi?port=5060&proto=tcp",
		 $text{'fw_open_btn'}) ]);
print &ui_columns_row([
	"$rtpstart:$rtpend/udp", &text('fw_rtp', $rtpstart, $rtpend),
	$rtp_open ? $text{'fw_open'} : $text{'fw_closed'},
	$rtp_open ? '' :
	&ui_link("firewall_open.cgi?port=$rtpstart:$rtpend&proto=udp",
		 $text{'fw_open_btn'}) ]);
print &ui_columns_end();

print &ui_subheading($text{'fw_current'});
print "<pre class='am_logview'>".&html_escape(defined($st) ? $st :
					       $text{'fw_ustatus'})."</pre>\n";

&ui_print_footer("index.cgi", $text{'index_return'});
