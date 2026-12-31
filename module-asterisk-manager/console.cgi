#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Asterisk CLI console

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name, %userconfig, $module_config_directory);
&ReadParse();

&ui_print_header(undef, $text{'cli_title'}, "", undef, 1, 1);
&acl_can('console') || &error($text{'cli_notallowed'});

if ($in{'cmd'} ne '') {
	my $cmd = $in{'cmd'};
	$cmd =~ s/[\r\n]//g;
	&error($text{'cli_ecmd_empty'}) if ($cmd eq '');
	my $out = &run_cli($cmd);

	# Save to history
	my @hist = split(/\0/, $userconfig{'history'});
	@hist = grep { $_ ne $cmd } ($cmd, @hist);
	@hist = @hist[0..$config{'console_history'}-1]
		if (int(@hist) > $config{'console_history'});
	$userconfig{'history'} = join("\0", @hist);
	&write_file("$module_config_directory/uconfig", \%userconfig);

	print &ui_subheading(&html_escape($cmd));
	print "<pre class='am_logview'>";
	print &html_escape($out ne '' ? $out : $text{'status_none'});
	print "</pre>\n";
	}

print &ui_form_start("console.cgi", "post");
print &ui_table_start($text{'cli_title'});
print &ui_table_row($text{'cli_cmd'},
	&ui_textbox("cmd", $in{'cmd'}, 60));
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'cli_run'} ] ]);

my @hist = grep { /\S/ } split(/\0/, $userconfig{'history'});
if (@hist) {
	print &ui_subheading($text{'cli_history'});
	print "<ul class='am_history'>\n";
	foreach my $h (@hist) {
		print "<li>", &ui_link("console.cgi?cmd=".&urlize($h),
				       &html_escape($h)),"</li>\n";
		}
	print "</ul>\n";
	}

&ui_print_footer("index.cgi", $text{'index_return'});
