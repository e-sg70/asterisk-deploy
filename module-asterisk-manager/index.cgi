#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Dashboard : live asterisk statistics + quick actions + log viewer

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

my $ver = &asterisk_version();
&ui_print_header($ver ? &text('index_version', $ver) : undef,
		 $text{'index_title'}, "", undef, 1, 1, 0,
		 &help_search_link("asterisk", "man"));

# Check that asterisk is installed
my $err = &check_asterisk();
if ($err) {
	print &text('index_notinstalled', &html_escape($config{'asterisk_cmd'})),
	      "<p>\n";
	&ui_print_footer("/", $text{'index_return'});
	return;
	}

# Tab buttons for the module sections
my @tabs = &module_tabs();
if (@tabs) {
	print &ui_subheading($text{'index_seclinks'});
	print "<div class='am_tabs'>\n";
	foreach my $t (@tabs) {
		print &ui_link($t->[2], $t->[1], 'btn btn-primary am_tab');
		print "\n";
		}
	print "</div>\n";
	print &ui_hr();
	}

# ============ Live statistics ============
my $running = &is_running();
if (!$running) {
	print &ui_alert($text{'index_stopped'}, 'warning');
	print &ui_buttons_start();
	print &ui_buttons_row("service_start.cgi", $text{'index_start'},
			      $text{'index_startdesc'});
	print &ui_buttons_row("service_reload.cgi", $text{'index_reload'},
			      $text{'index_reloaddesc'});
	print &ui_buttons_end();
	&ui_print_footer("/", $text{'index_return'});
	return;
	}
my $pid = &get_service_pid();
print &ui_alert(&text('index_running', $pid), 'success');

my $st = &get_asterisk_stats();
my %ch = &parse_stat_channels($st->{'channels'});
my %cl = &parse_stat_calls($st->{'calls'});

# Endpoint/contact counting from pjsip output
my @ep_lines = split(/\n/, $st->{'endpoints'} // '');
my $eps_total = 0;
foreach my $l (@ep_lines) {
	$eps_total++ if ($l =~ /^\s*Endpoint:/ && $l !~ /Endpoint\/CID/);
	}
my $eps_avail = &count_stat($st->{'endpoints'}, qr/Avail\s/);
my $eps_unavail = &count_stat($st->{'endpoints'}, qr/Unavailable\s/);
my $eps_offline = &count_stat($st->{'endpoints'}, qr/Offline\s/);
my $regs_ok = &count_stat($st->{'regs_out'}, qr/Registered/);
my $regs_total = 0;
foreach my $l (split(/\n/, $st->{'regs_out'} // '')) {
	$regs_total++ if ($l =~ /^\s*Registration:/ && $l !~ /Registration:/i ? 0 : 0);
	}
$regs_total = &count_stat($st->{'regs_out'}, qr/^ Regulation|^ R/) if 0;
$regs_total = ($st->{'regs_out'} =~ /Objects found:\s*(\d+)/) ? $1 : 0;
my $contacts_ok = &count_stat($st->{'contacts'}, qr/\bAvail\b/);
my $contacts_total = ($st->{'contacts'} =~ /Objects found:\s*(\d+)/) ? $1 : 0;

# Uptime
my $uptime_txt = '';
if ($st->{'uptime'} =~ /System uptime:\s*(.+)/i) {
	$uptime_txt = $1;
	$uptime_txt =~ s/\s+$//;
	}

# sysinfo extras
my $sysinfo = $st->{'sysinfo'} || '';
my ($mem_used, $mem_total) = ('', '');
if ($sysinfo =~ /(\d+)\s+of\s+(\d+)\s+bytes allocated/i) {
	$mem_used = &nice_size($1);
	}
my $loadavg = '';
if ($sysinfo =~ /System load statistics:[\s\S]*?1 min.*?([\d.]+)/i) {
	$loadavg = $1;
	}

# ---- Stat cards table ----
print &ui_subheading($text{'stat_title'});
print <<'AMCSS';
<style>
.am_stat { background:#f5f8fb; border:1px solid #dce6ef; border-radius:10px;
           padding:14px 8px; margin:4px; }
.am_stat_num { font-size:220%; font-weight:bold; color:#1f618d; }
.am_stat_lbl { font-weight:bold; margin-top:2px; }
.am_stat_sub { font-size:85%; color:#667; margin-top:2px; }
</style>
AMCSS
print "<table class='ui_table statcards' width='100%'><tbody><tr class='ui_form_pair'>\n";

my @cards = (
	[ $text{'stat_channels'}, defined($ch{'active'}) ? $ch{'active'} : '-',
	  $text{'stat_channels_d'} ],
	[ $text{'stat_calls'}, defined($cl{'total'}) ? $cl{'total'} : '-',
	  defined($cl{'processed'}) ?
	  &text('stat_processed', $cl{'processed'}) : '&nbsp;' ],
	[ $text{'stat_eps'}, $eps_total || '-',
	  &text('stat_eps_d', $eps_avail || 0, $eps_unavail || 0,
		$eps_offline || 0) ],
	[ $text{'stat_regs'}, $regs_total || '0',
	  &text('stat_regs_d', $regs_ok || 0) ],
	[ $text{'stat_contacts'}, $contacts_total || '0',
	  &text('stat_contacts_d', $contacts_ok || 0) ],
	);
foreach my $card (@cards) {
	print "<td class='ui_form_value' align='center' width='20%'>".
	      "<div class='am_stat'><div class='am_stat_num'>".
	      &html_escape($card->[1])."</div>".
	      "<div class='am_stat_lbl'>".$card->[0]."</div>".
	      "<div class='am_stat_sub'>".$card->[2]."</div></div></td>\n";
	}
print "</tr></tbody></table>\n";

# ---- Detail tables ----
print &ui_columns_start([ $text{'stat_uptime'}, $text{'stat_engine'} ]);
print &ui_columns_row([ $uptime_txt || '-',
			$mem_used ne '' ? &text('stat_mem', $mem_used) : '-' ]);
print &ui_columns_end();

# ---- Quick security snapshot ----
if (&acl_can('security') && &fail2ban_installed()) {
	print &ui_subheading($text{'stat_sec'});
	my $jail = $config{'fail2ban_jail'} || 'asterisk';
	my $fst = &f2b_jail_status($jail);
	if (defined($fst)) {
		my %fs = &f2b_parse_status($fst);
		print &ui_columns_start(
			[ $text{'sec_failed'}, $text{'sec_banned'},
			  $text{'sec_banned_ips'}, "" ]);
		print &ui_columns_row([
			$fs{'failed'}, $fs{'banned'},
			$fs{'ips'} ? join(", ", @{$fs{'ips'}}) : '-',
			&ui_link("security.cgi", $text{'sec_open'}) ]);
		print &ui_columns_end();
		}
	}

# ============ Service control ============
print &ui_subheading($text{'index_service'});
print &ui_buttons_start();
print &ui_buttons_row("service_restart.cgi", $text{'index_restart'},
		      $text{'index_restartdesc'});
print &ui_buttons_row("service_stop.cgi", $text{'index_stop'},
		      $text{'index_stopdesc'});
print &ui_buttons_row("service_reload.cgi", $text{'index_reload'},
		      $text{'index_reloaddesc'});
print &ui_buttons_end();

# ============ Log viewer ============
print &ui_subheading($text{'index_logs'});
my @logs = &list_log_files();
my %acl = &get_module_acl();
if (!$acl{'logs'}) {
	# No permission for logs
	}
elsif (!@logs) {
	print $text{'logs_none'},"<p>\n";
	}
else {
	my $sel = $in{'log'} || $logs[0]->[0];
	my ($found) = grep { $_->[0] eq $sel } @logs;
	$sel = $logs[0]->[0] if (!$found);
	my $lines = $in{'lines'} ne '' ? $in{'lines'} : $config{'log_lines'};
	print &ui_form_start("index.cgi", "get");
	print &ui_table_start($text{'index_logs'});
	print &ui_table_row($text{'index_logfile'},
		&ui_select("log", $sel,
			   [ map { [ $_->[0], $_->[1] ] } @logs ]));
	print &ui_table_row($text{'index_lines'},
		&ui_textbox("lines", $lines, 8));
	print &ui_table_end();
	print &ui_form_end([ [ undef, $text{'index_show'} ] ]);

	if (!-r $sel) {
		print &ui_alert(&text('logs_efile', &html_escape($sel)),
				'warning');
		}
	else {
		print &ui_subheading(&html_escape($sel));
		print "<pre class='am_logview'>";
		my $out = &read_log_tail($sel, $lines);
		print &html_escape($out ne '' ? $out : $text{'logs_none'});
		print "</pre>\n";
		print &ui_link("view_log.cgi?log=".&urlize($sel).
			       "&lines=".&urlize($lines).
			       "&download=1", $text{'logs_download'});
		print "<p>\n";
		}
	}

&ui_print_footer("/", $text{'index_return'});
